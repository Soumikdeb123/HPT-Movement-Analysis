// One public HTTPS endpoint; upstreams and MySQL remain on this PC.
// Only application routes are exposed. No request bodies or tokens are logged.
const http = require('node:http');
const HOP = ['connection', 'keep-alive', 'proxy-authenticate', 'proxy-authorization',
  'te', 'trailer', 'transfer-encoding', 'upgrade'];
function cleanHeaders(headers) {
  const out = {...headers};
  for (const name of (headers.connection || '').split(',')) delete out[name.trim().toLowerCase()];
  for (const name of HOP) delete out[name];
  return out;
}
function createGateway({authPort = 3000, analysisPort = 8000} = {}) {
  const server = http.createServer((req, res) => {
    const reply = (status, body) => {
      res.writeHead(status, {'content-type': 'application/json', 'cache-control': 'no-store'});
      res.end(JSON.stringify(body));
    };
    if (req.method === 'GET' && req.url === '/health') {
      reply(200, {status: 'ok', service: 'hpt-internet-gateway'}); return;
    }
    const path = (req.url || '').split('?')[0];
    let port;
    if ((req.method === 'POST' && ['/api/auth/login', '/api/auth/signIn'].includes(path)) ||
        (req.method === 'GET' && path === '/api/auth/session')) port = authPort;
    else if (/^\/api\/(?:analyses|players)(?:\/|$)/.test(path) &&
        ['GET', 'POST', 'PATCH', 'DELETE', 'HEAD'].includes(req.method)) port = analysisPort;
    else { reply(404, {error: 'Endpoint not available'}); return; }
    if (port === analysisPort && !/^Bearer \S+$/.test(req.headers.authorization || '')) {
      reply(401, {error: 'Please sign in.'}); return;
    }
    const headers = cleanHeaders(req.headers);
    headers.host = `127.0.0.1:${port}`;
    // Streams uploads and video range responses; never buffers a whole video.
    const upstream = http.request({hostname: '127.0.0.1', port, method: req.method,
      path: req.url, headers}, response => {
      const responseHeaders = cleanHeaders(response.headers);
      responseHeaders['cache-control'] = 'no-store';
      res.writeHead(response.statusCode, responseHeaders);
      response.on('error', () => res.destroy());
      response.pipe(res);
    });
    upstream.setTimeout(10 * 60 * 1000, () => upstream.destroy());
    upstream.on('error', () => {
      if (!res.headersSent && !res.destroyed) reply(502, {error: 'PC backend unavailable'});
      else res.destroy();
    });
    req.on('aborted', () => upstream.destroy());
    res.on('close', () => { if (!res.writableFinished) upstream.destroy(); });
    req.pipe(upstream);
  });
  server.requestTimeout = 10 * 60 * 1000;
  return server;
}
module.exports = {createGateway};
if (require.main === module) {
  createGateway().listen(8787, '127.0.0.1', () => console.log('HPT gateway listening on 127.0.0.1:8787'));
}
