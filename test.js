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
  // puntuación: un dron a la derecha, a la misma profundidad
  walk(8, 200); walk(4, 20); walk(2, 1);
  const before = w.score(); w.take_sounds();
  run(12); w.add_enemy(w.pos_x() + 80, w.depth(), 0); w.shoot(); run(20);
  assert(w.score() > before, 'el disparo no puntúa'); assert(w.take_sounds() & 4, 'sin sonido de acierto');
  // subir de nivel: enemigos a tiro hasta llegar al 5
  assert.strictEqual(w.level(), 1);
  for (let i = 0; i < 200 && w.level() < 5; i++) {
    walk(2, 200); walk(1, 60); walk(2, 1); // en medio, mirando a la derecha
    w.add_enemy(w.pos_x() + 70, w.depth(), i % 2 ? 2 : 0);
    for (let j = 0; j < 4; j++) { w.shoot(); run(12); }
  }
  assert.strictEqual(w.level(), 5, 'no sube de nivel');
  // nadie muere: tras mucho tiempo rodeado de drones se puede seguir jugando
  run(5000); w.jump(); run(15); assert(w.height() > 30, 'deja de responder');
  console.log('OK: camina, salta, dispara, puntúa, sube de nivel y nunca muere');
});
