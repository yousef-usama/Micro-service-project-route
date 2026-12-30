// Container entrypoint. The services read their configuration from environment
// variables, but secrets must not be stored in plain-text environment variables.
// This reads the mounted secret files, sets the variables inside this process
// only, waits for Redis, and then starts the unmodified service.
const fs = require('node:fs');
const net = require('node:net');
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

/** Resolves to true if Redis accepts the password and answers PING. */
function redisAnswers(host, port, password) {
  return new Promise((resolve) => {
    const socket = net.connect({ host, port, timeout: 2000 });
    let reply = '';
    const done = (ok) => { socket.destroy(); resolve(ok); };
    socket.on('connect', () => {
      socket.write(`*2\r\n$4\r\nAUTH\r\n$${Buffer.byteLength(password)}\r\n${password}\r\n*1\r\n$4\r\nPING\r\n`);
    });
    socket.on('data', (chunk) => {
      reply += chunk;
      if (reply.includes('+PONG')) done(true);
      else if (reply.includes('-')) done(false); // wrong password, or still loading its data
    });
    socket.on('timeout', () => done(false));
    socket.on('error', () => done(false));
    socket.on('close', () => done(false));
  });
}

/**
 * The services' Redis client has a trap: if its very first connection attempt
 * fails, it never reconnects after a later outage. Starting the service only
 * once Redis answers avoids that without changing the application.
 */
async function waitForRedis(host, port, password) {
  const deadline = Date.now() + 60_000;
  while (!(await redisAnswers(host, port, password))) {
    if (Date.now() > deadline) throw new Error(`redis at ${host}:${port} did not answer within 60 seconds`);
    await new Promise((resolve) => setTimeout(resolve, 500));
  }
}

async function main() {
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
  const redisPassword = requireSecret('redis_password');
  const redisHost = env.REDIS_HOST || 'redis';
  const redisPort = Number(env.REDIS_PORT || 6379);
  env.REDIS_URL = `redis://:${encodeURIComponent(redisPassword)}@${redisHost}:${redisPort}`;
  await waitForRedis(redisHost, redisPort, redisPassword);

  require(env.APP_ENTRY || '/app/src/index.js');
}

main().catch((err) => {
  console.error(JSON.stringify({ ts: new Date().toISOString(), level: 'error', service: 'load-secrets', msg: err.message }));
  process.exit(1);
});
