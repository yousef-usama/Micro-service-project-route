// Container entrypoint. The services read their configuration from environment
// variables, but secrets must not be stored in plain-text environment variables.
// This reads the mounted secret files, sets the variables inside this process
// only, and then starts the unmodified service.
const fs = require('node:fs');
const path = require('node:path');

const DIR = process.env.SECRETS_DIR || '/run/secrets';

function readSecret(name) {
  let value;
  try {
    value = fs.readFileSync(path.join(DIR, name), 'utf8').trim();
  } catch (err) {
    if (err.code === 'ENOENT') return undefined; // not every service gets every secret
    throw err;
  }
  if (!value) throw new Error(`secret file "${name}" is empty`);
  return value;
}

function requireSecret(name) {
  const value = readSecret(name);
  if (!value) throw new Error(`secret file "${name}" is missing from ${DIR}`);
  return value;
}

function main() {
  const env = process.env;
  for (const [variable, file] of Object.entries({
    JWT_SECRET: 'jwt_secret',
    INTERNAL_TOKEN: 'internal_token',
    ADMIN_PASSWORD: 'admin_password',
  })) {
    const value = readSecret(file);
    if (value) env[variable] = value;
  }

  if (env.DB_NAME) {
    const user = encodeURIComponent(env.DB_USER || 'app');
    const password = encodeURIComponent(requireSecret('db_password'));
    env.DATABASE_URL = `postgres://${user}:${password}@${env.DB_HOST || 'postgres'}:${env.DB_PORT || 5432}/${env.DB_NAME}`;
  }
  const redisPassword = encodeURIComponent(requireSecret('redis_password'));
  env.REDIS_URL = `redis://:${redisPassword}@${env.REDIS_HOST || 'redis'}:${env.REDIS_PORT || 6379}`;

  require(env.APP_ENTRY || '/app/src/index.js');
}

try {
  main();
} catch (err) {
  console.error(JSON.stringify({ ts: new Date().toISOString(), level: 'error', service: 'load-secrets', msg: err.message }));
  process.exit(1);
}
