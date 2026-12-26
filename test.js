// node test.js  ->  comprueba movimiento, salto y disparo en el WASM compilado
const assert = require('assert'), fs = require('fs');
WebAssembly.instantiate(fs.readFileSync(__dirname + '/chispa.wasm')).then(({instance: {exports: w}}) => {
  const run = n => { for (let i = 0; i < n; i++) w.step(); };
  const walk = (mask, n) => { w.hold(mask); run(n); w.hold(0); };
  run(1); assert.strictEqual(w.facing(), 0, 'empieza de frente');
  let x = w.pos_x(); walk(1, 10); assert(w.pos_x() < x && w.facing() === 2, 'izquierda');
  x = w.pos_x(); walk(2, 10); assert(w.pos_x() > x && w.facing() === 3, 'derecha');
  walk(4, 200); assert.strictEqual(w.depth(), 1, 'se acerca y para en el límite'); assert.strictEqual(w.facing(), 0);
  walk(8, 200); assert.strictEqual(w.depth(), 0, 'se aleja'); assert.strictEqual(w.facing(), 1);
  walk(1, 500); assert(w.pos_x() >= 30, 'no sale de pantalla');
  w.jump(); run(15); assert(w.height() > 30, 'no salta');
  run(60); assert.strictEqual(w.height(), 0, 'no aterriza');
  w.shoot(); w.shoot(); assert.strictEqual(w.active_shots(), 1, 'cadencia');
  run(100); assert.strictEqual(w.active_shots(), 0, 'la chispa no desaparece');
  console.log('OK: camina, se acerca, se aleja, salta y dispara');
});
