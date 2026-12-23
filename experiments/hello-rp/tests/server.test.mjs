import assert from 'node:assert/strict';
import { createHash, generateKeyPairSync, randomBytes, sign } from 'node:crypto';
import { request as httpRequest } from 'node:http';
import { after, before, mock, test } from 'node:test';
import { startServer } from '../server.mjs';

let server;
let origin;

before(async () => {
  ({ server, origin } = await startServer({ port: 0 }));
});

after(async () => {
  await new Promise((resolve) => server.close(resolve));
});

async function session() {
  const page = await fetch(origin);
  assert.equal(page.status, 200);
  const cookie = page.headers.get('set-cookie')?.split(';')[0];
  assert.match(cookie, /^aedae_demo=[A-Za-z0-9_-]{43}$/);
  return cookie;
}

async function post(path, cookie, body = {}, extraHeaders = {}) {
  return fetch(`${origin}${path}`, {
    method: 'POST',
    headers: { Origin: origin, Cookie: cookie, 'Content-Type': 'application/json', ...extraHeaders },
    body: JSON.stringify(body),
  });
}

test('loopback page has a strict session cookie and no-store headers', async () => {
  const page = await fetch(origin);
  assert.equal(page.status, 200);
  assert.match(page.headers.get('set-cookie'), /HttpOnly; SameSite=Strict/);
  assert.equal(page.headers.get('cache-control'), 'no-store');
  assert.match(page.headers.get('content-security-policy'), /default-src 'none'/);
  assert.match(await page.text(), /NOT THE WINDOWS PLUGIN/);
});

test('host, origin, and session are required', async () => {
  const cookie = await session();
  const badHostStatus = await new Promise((resolve, reject) => {
    const request = httpRequest(`${origin}/api/status`, {
      method: 'POST', headers: { Host: 'other.localhost', Origin: origin, Cookie: cookie },
    }, (response) => {
      response.resume();
      response.on('end', () => resolve(response.statusCode));
    });
    request.on('error', reject);
    request.end();
  });
  assert.equal(badHostStatus, 400);
  const badOrigin = await post('/api/status', cookie, {}, { Origin: 'http://evil.example' });
  assert.equal(badOrigin.status, 403);
  const noSession = await post('/api/status', 'aedae_demo=missing');
  assert.equal(noSession.status, 401);
});

test('challenges are one-use, session-bound, and cancelable', async () => {
  const alice = await session();
  const bob = await session();
  const aliceOptions = await post('/api/register/options', alice);
  const bobOptions = await post('/api/register/options', bob);
  assert.equal(aliceOptions.status, 200);
  assert.equal(bobOptions.status, 200);
  const a = await aliceOptions.json();
  const b = await bobOptions.json();
  assert.notEqual(a.challenge, b.challenge);
  assert.equal(a.rp.id, 'localhost');
  assert.equal(a.authenticatorSelection.userVerification, 'required');
  const rejected = await post('/api/register/verify', alice, { id: 'not-a-credential' });
  assert.equal(rejected.status, 400);
  const replay = await post('/api/register/verify', alice, { id: 'not-a-credential' });
  assert.equal(replay.status, 400);
  assert.match((await replay.json()).error, /not requested/);
  const cancel = await post('/api/cancel', bob);
  assert.equal(cancel.status, 200);
  const afterCancel = await post('/api/register/verify', bob, { id: 'not-a-credential' });
  assert.equal(afterCancel.status, 400);
  assert.match((await afterCancel.json()).error, /not requested/);
});

test('body and content type are bounded', async () => {
  const cookie = await session();
  await post('/api/register/options', cookie);
  const tooLarge = await post('/api/register/verify', cookie, { payload: 'x'.repeat(70_000) });
  assert.equal(tooLarge.status, 400);
  await post('/api/register/options', cookie);
  const wrongType = await post('/api/register/verify', cookie, {}, { 'Content-Type': 'text/plain' });
  assert.equal(wrongType.status, 400);
});

test('only direct or same-origin page loads create a session', async () => {
  for (const site of ['cross-site', 'same-site']) {
    // More requests than the session limit: none of them may use up a slot.
    for (let i = 0; i < 130; i++) {
      const page = await fetch(origin, { headers: { 'Sec-Fetch-Site': site } });
      assert.equal(page.status, 200);
      assert.equal(page.headers.get('set-cookie'), null);
      await page.arrayBuffer();
    }
  }
  for (const site of ['none', 'same-origin']) {
    const page = await fetch(origin, { headers: { 'Sec-Fetch-Site': site } });
    assert.equal(page.status, 200);
    assert.match(page.headers.get('set-cookie'), /^aedae_demo=/);
  }
});

const sha256 = (data) => createHash('sha256').update(data).digest();

// Minimal software authenticator with ephemeral keys, so verification can really succeed.
// ES256 by default; 'ed25519' supports registration only.
function authenticator(type = 'ec') {
  const { publicKey, privateKey } = generateKeyPairSync(type, { namedCurve: 'P-256' });
  const jwk = publicKey.export({ format: 'jwk' });
  const rawID = randomBytes(32);
  const id = rawID.toString('base64url');
  const clientData = (type, challenge) => Buffer.from(JSON.stringify({ type, challenge, origin, crossOrigin: false }));
  const header = (flags, counter) => {
    const suffix = Buffer.alloc(5);
    suffix.writeUInt8(flags);
    suffix.writeUInt32BE(counter, 1);
    return Buffer.concat([sha256('localhost'), suffix]);
  };
  const answer = (response) => ({ id, rawId: id, type: 'public-key', clientExtensionResults: {}, response });
  return {
    register({ challenge }) {
      const authData = Buffer.concat([
        header(0x45, 0), // user present, user verified, attested credential data
        Buffer.alloc(16), Buffer.from([0, rawID.length]), rawID,
        ...(type === 'ec' ? [
          // COSE key: {1: 2 (EC2), 3: -7 (ES256), -1: 1 (P-256), -2: x, -3: y}
          Buffer.from('a5010203262001215820', 'hex'), Buffer.from(jwk.x, 'base64url'),
          Buffer.from('225820', 'hex'), Buffer.from(jwk.y, 'base64url'),
        ] : [
          // COSE key: {1: 1 (OKP), 3: -8 (EdDSA), -1: 6 (Ed25519), -2: x}
          Buffer.from('a4010103272006215820', 'hex'), Buffer.from(jwk.x, 'base64url'),
        ]),
      ]);
      // CBOR: {"fmt": "none", "attStmt": {}, "authData": bytes}
      const attestationObject = Buffer.concat([
        Buffer.from([0xa3, 0x63]), Buffer.from('fmt'), Buffer.from([0x64]), Buffer.from('none'),
        Buffer.from([0x67]), Buffer.from('attStmt'), Buffer.from([0xa0, 0x68]), Buffer.from('authData'),
        Buffer.from([0x58, authData.length]), authData,
      ]);
      return answer({
        clientDataJSON: clientData('webauthn.create', challenge).toString('base64url'),
        attestationObject: attestationObject.toString('base64url'),
        transports: ['internal'],
      });
    },
    authenticate({ challenge }, counter) {
      const client = clientData('webauthn.get', challenge);
      const authData = header(0x05, counter); // user present, user verified
      return answer({
        clientDataJSON: client.toString('base64url'),
        authenticatorData: authData.toString('base64url'),
        signature: sign('sha256', Buffer.concat([authData, sha256(client)]), privateKey).toString('base64url'),
      });
    },
  };
}

async function options(kind, cookie) {
  const response = await post(`/api/${kind}/options`, cookie);
  assert.equal(response.status, 200);
  return response.json();
}

async function status(cookie) {
  return (await post('/api/status', cookie)).json();
}

test('registration rejects an algorithm that was not offered', async () => {
  const cookie = await session();
  const offered = await options('register', cookie);
  assert.deepEqual(offered.pubKeyCredParams.map((item) => item.alg), [-7, -257]);
  const result = await post('/api/register/verify', cookie, authenticator('ed25519').register(offered));
  assert.equal(result.status, 400);
  assert.deepEqual(await status(cookie), { registered: false, authenticated: false });
});

async function registeredSession() {
  const cookie = await session();
  const device = authenticator();
  const verified = await post('/api/register/verify', cookie, device.register(await options('register', cookie)));
  assert.deepEqual(await verified.json(), { verified: true });
  return { cookie, device };
}

// Runs `interrupt` after the server consumed the challenge but before the request body is complete.
async function verifyInterruptedDuringBody(kind, cookie, body, interrupt) {
  const payload = Buffer.from(JSON.stringify(body));
  // The server's own listener runs first and consumes the challenge synchronously.
  const consumed = new Promise((resolve) => server.once('request', resolve));
  let request;
  const result = new Promise((resolve, reject) => {
    request = httpRequest(`${origin}/api/${kind}/verify`, {
      method: 'POST',
      headers: {
        Origin: origin, Cookie: cookie, 'Content-Type': 'application/json', 'Content-Length': payload.length,
      },
    }, async (response) => {
      try {
        const chunks = [];
        for await (const chunk of response) chunks.push(chunk);
        resolve({ status: response.statusCode, body: JSON.parse(Buffer.concat(chunks).toString()) });
      } catch (error) {
        reject(error);
      }
    });
    request.on('error', reject);
  });
  request.write(payload.subarray(0, 10));
  await consumed;
  await interrupt();
  request.end(payload.subarray(10));
  return result;
}

// Runs `interrupt` while the server is inside WebCrypto, then lets the genuine result through.
async function verifyInterruptedDuringCrypto(kind, cookie, body, interrupt) {
  const method = kind === 'register' ? 'digest' : 'verify';
  const original = crypto.subtle[method];
  const entered = Promise.withResolvers();
  const release = Promise.withResolvers();
  const gate = mock.method(crypto.subtle, method, async (...args) => {
    const value = await original.apply(crypto.subtle, args);
    entered.resolve();
    await release.promise;
    return value;
  });
  try {
    const pending = post(`/api/${kind}/verify`, cookie, body);
    // If verification never reaches WebCrypto, fail instead of waiting forever.
    await Promise.race([entered.promise, pending.then(() => assert.fail('verification skipped WebCrypto'))]);
    await interrupt();
    release.resolve();
    const response = await pending;
    return { status: response.status, body: await response.json() };
  } finally {
    release.resolve();
    gate.mock.restore();
  }
}

const invalidated = { status: 400, body: { error: 'ceremony canceled or expired' } };

// Moves the server's clock just past the two-minute challenge lifetime for the rest of the test.
function expireChallenge(t) {
  const now = Date.now;
  t.mock.method(Date, 'now', () => now() + 2 * 60_000 + 1000);
}

for (const [phase, verifyInterrupted] of [
  ['the request body is pending', verifyInterruptedDuringBody],
  ['cryptographic verification is running', verifyInterruptedDuringCrypto],
]) {
  for (const [event, interruptWith] of [
    ['cancel', async (cookie) => assert.equal((await post('/api/cancel', cookie)).status, 200)],
    ['a replacement ceremony', (cookie, kind) => options(kind, cookie)],
    ['challenge expiry', (cookie, kind, t) => expireChallenge(t)],
  ]) {
    test(`${event} invalidates registration while ${phase}`, async (t) => {
      const cookie = await session();
      const answer = authenticator().register(await options('register', cookie));
      const result = await verifyInterrupted('register', cookie, answer, () => interruptWith(cookie, 'register', t));
      assert.deepEqual(result, invalidated);
      assert.deepEqual(await status(cookie), { registered: false, authenticated: false });
    });

    test(`${event} invalidates sign-in while ${phase}`, async (t) => {
      const { cookie, device } = await registeredSession();
      const answer = device.authenticate(await options('authenticate', cookie), 5);
      const result = await verifyInterrupted('authenticate', cookie, answer, () => interruptWith(cookie, 'authenticate', t));
      assert.deepEqual(result, invalidated);
      assert.deepEqual(await status(cookie), { registered: true, authenticated: false });
      // A lower counter is accepted only if the interrupted ceremony did not store its counter of 5.
      const next = device.authenticate(await options('authenticate', cookie), 3);
      assert.deepEqual(await (await post('/api/authenticate/verify', cookie, next)).json(), { verified: true });
      assert.deepEqual(await status(cookie), { registered: true, authenticated: true });
    });
  }
}
