// Kubernetes init container. The services create their tables and seed data at
// startup without a lock, so two replicas starting on an empty database could
// collide or seed twice. This runs the unmodified service once, under a Postgres
// advisory lock, until it is healthy. Replicas therefore initialise one at a time.
// Started through load-secrets.js, which provides DATABASE_URL.
const { spawn } = require('node:child_process');
const { once } = require('node:events');
const { setTimeout: sleep } = require('node:timers/promises');
const { Client } = require('/app/node_modules/pg');

const LOCK_ID = 727001;
const DEADLINE = Date.now() + 120_000;

async function connect() {
  for (;;) {
    const client = new Client({ connectionString: process.env.DATABASE_URL, connectionTimeoutMillis: 3000 });
    client.on('error', () => {});
    try {
      await client.connect();
      return client;
    } catch (err) {
      await client.end().catch(() => {});
      if (Date.now() > DEADLINE) throw err;
      await sleep(1000);
    }
  }
}

async function main() {
  const client = await connect();
  await client.query('SELECT pg_advisory_lock($1)', [LOCK_ID]); // released when the connection closes
  const child = spawn(process.execPath, ['/app/src/index.js'], { stdio: 'inherit' });
  try {
    for (;;) {
      if (child.exitCode !== null) throw new Error(`service exited with code ${child.exitCode}`);
      const ok = await fetch(`http://127.0.0.1:${process.env.PORT}/health`, { signal: AbortSignal.timeout(2000) })
        .then((r) => r.ok, () => false);
      if (ok) break;
      if (Date.now() > DEADLINE) throw new Error('timed out waiting for the service');
      await sleep(250);
    }
  } finally {
    if (child.exitCode === null) {
      child.kill('SIGTERM');
      await once(child, 'exit');
    }
    await client.end();
  }
  console.log(JSON.stringify({ ts: new Date().toISOString(), level: 'info', service: 'init-db', msg: 'database initialised' }));
}

main().catch((err) => {
  console.error(JSON.stringify({ ts: new Date().toISOString(), level: 'error', service: 'init-db', msg: err.message }));
  process.exit(1);
});
