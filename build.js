// node build.js  ->  compila el WASM y genera index.html autocontenido
const {execSync} = require('child_process'), fs = require('fs');
process.chdir(__dirname);
execSync('zig build-exe chispa.zig -target wasm32-freestanding -O ReleaseSmall -fno-entry -rdynamic', {stdio:'inherit'});
fs.writeFileSync('index.html', fs.readFileSync('plantilla.html','utf8').replace('__WASM__', fs.readFileSync('chispa.wasm').toString('base64')));
fs.rmSync('chispa.wasm.o', {force:true});
