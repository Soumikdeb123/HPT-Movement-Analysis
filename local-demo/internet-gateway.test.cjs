const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const {createGateway} = require('./internet-gateway.cjs');
const listen = server => new Promise(resolve => server.listen(0, '127.0.0.1', () => resolve(server.address().port)));
const close = server => new Promise(resolve => { server.close(resolve); server.closeAllConnections(); });
test('routes auth and streamed video requests; preserves range and denies non-app routes', async () => {
  const auth = http.createServer((req,res) => {
    let body=''; req.on('data', b=>body+=b); req.on('end', () => {
      res.setHeader('content-type','application/json');
      res.end(JSON.stringify({path:req.url,body}));
    });
  });
  const analysis = http.createServer((req,res) => {
    if(req.url.endsWith('/video')) {
      assert.equal(req.headers.range,'bytes=1-3');
      assert.equal(req.headers.authorization,'Bearer test-token');
      res.writeHead(206, {'content-range':'bytes 1-3/5','content-type':'video/mp4'});
      res.end('bcd'); return;
    }
    let size=0; req.on('data',b=>size+=b.length); req.on('end',()=>res.end(String(size)));
  });
  const gateway=createGateway({authPort:await listen(auth), analysisPort:await listen(analysis)});
  const url=`http://127.0.0.1:${await listen(gateway)}`;
  try {
    const login=await fetch(url+'/api/auth/login',{method:'POST',body:'{"email":"test"}',headers:{'content-type':'application/json'}});
    assert.deepEqual(await login.json(), {path:'/api/auth/login',body:'{"email":"test"}'});
    for(const path of ['/api/auth/view-emails','/docs','/.env','http://example.com/']) {
      const res=await fetch(url+'/'+path.replace(/^\//,'')); assert.equal(res.status,404);
    }
    assert.equal((await fetch(url+'/api/analyses')).status,401);
    assert.equal((await fetch(url+'/api/players')).status,401);
    for(const path of ['/api/players/test','/api/analyses/test/movement-moments/event']) {
      const patched = await fetch(url+path,{method:'PATCH',headers:{Authorization:'Bearer test-token','Content-Type':'application/json'},body:'{}'});
      assert.equal(patched.status,200); assert.equal(await patched.text(),'2');
    }
    const video=await fetch(url+'/api/analyses/test/video',{headers:{Authorization:'Bearer test-token',Range:'bytes=1-3'}});
    assert.equal(video.status,206); assert.equal(video.headers.get('content-range'),'bytes 1-3/5'); assert.equal(await video.text(),'bcd');
    const uploaded=await fetch(url+'/api/analyses',{method:'POST',headers:{Authorization:'Bearer test-token'},body:Buffer.alloc(1024*1024)});
    assert.equal(await uploaded.text(),String(1024*1024));
    await close(analysis);
    assert.equal((await fetch(url+'/api/analyses',{headers:{Authorization:'Bearer test-token'}})).status,502);
  } finally { await close(gateway); await close(auth); if(analysis.listening) await close(analysis); }
});
