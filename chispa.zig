// Chispa: hombre con casco, personaje original. Camina, se acerca, salta y dispara.
const W = 320;
const H = 180;

var fb: [W * H]u32 = undefined; // 0xAABBGGRR
var px: f32 = 160; // posición horizontal
var z: f32 = 0.25; // profundidad: 0 lejos, 1 junto a la cámara
var y: f32 = 0; // altura del salto, en unidades del muñeco
var vy: f32 = 0;
var buffer: u32 = 0; // salto pedido justo antes de aterrizar
var cooldown: u32 = 0;
var flash: u32 = 0;
var walk: u32 = 0;
var held: u32 = 0; // 1 izquierda, 2 derecha, 4 acercarse, 8 alejarse
const Face = enum(u32) { front, back, left, right };
var face: Face = .front;

const Shot = struct { x: f32, y: f32, r: f32, dx: f32, dy: f32, dr: f32, life: u32 };
var shots: [8]?Shot = @splat(null);

export fn pixels() [*]u32 {
    return &fb;
}
export fn hold(mask: u32) void {
    held = mask;
}
export fn jump() void {
    buffer = 8;
}
export fn height() f32 {
    return y;
}
export fn pos_x() f32 {
    return px;
}
export fn depth() f32 {
    return z;
}
export fn facing() u32 {
    return @intFromEnum(face);
}
export fn active_shots() u32 {
    var n: u32 = 0;
    for (shots) |s| n += @intFromBool(s != null);
    return n;
}

fn scale() f32 {
    return 1 + z * 1.75;
}
fn feet() f32 {
    return 112 + z * 64;
}

export fn shoot() void {
    if (cooldown > 0) return;
    const s = scale();
    const sy = feet() - (y + 33) * s;
    for (&shots) |*slot| {
        if (slot.* != null) continue;
        slot.* = switch (face) {
            .right => .{ .x = px + 28 * s, .y = sy, .r = 3 * s, .dx = 5, .dy = 0, .dr = 0, .life = 70 },
            .left => .{ .x = px - 28 * s, .y = sy, .r = 3 * s, .dx = -5, .dy = 0, .dr = 0, .life = 70 },
            // de frente la chispa viene hacia ti y crece; de espaldas se aleja
            .front => .{ .x = px + 14 * s, .y = sy, .r = 3 * s, .dx = 0.6, .dy = 1, .dr = 0.9, .life = 30 },
            .back => .{ .x = px + 14 * s, .y = sy, .r = 3 * s, .dx = 0, .dy = -1.2, .dr = -0.08 * s, .life = 30 },
        };
        cooldown = 10;
        flash = 6;
        return;
    }
}

export fn step() void {
    if (buffer > 0 and y == 0) {
        vy = 5.6;
        buffer = 0;
    }
    buffer -|= 1;
    cooldown -|= 1;
    flash -|= 1;
    y += vy;
    if (y > 0) {
        vy -= 0.3;
    } else {
        y = 0;
        vy = 0;
    }
    if (held & 1 != 0) {
        px -= 2;
        face = .left;
    }
    if (held & 2 != 0) {
        px += 2;
        face = .right;
    }
    if (held & 4 != 0) {
        z += 0.012;
        face = .front;
    }
    if (held & 8 != 0) {
        z -= 0.012;
        face = .back;
    }
    px = @min(@max(px, 30), W - 30);
    z = @min(@max(z, 0), 1);
    if (held != 0) walk +%= 1 else walk = 0;
    for (&shots) |*slot| {
        if (slot.*) |*s| {
            s.x += s.dx;
            s.y += s.dy;
            s.r = @max(s.r + s.dr, 1);
            s.life -= 1;
            if (s.life == 0 or s.x < -20 or s.x > W + 20) slot.* = null;
        }
    }
    draw();
}

fn fill(x0: f32, y0: f32, x1: f32, y1: f32, c: u32) void {
    var j: i32 = @max(@as(i32, @intFromFloat(@round(y0))), 0);
    while (j < @min(@as(i32, @intFromFloat(@round(y1))), H)) : (j += 1) {
        var i: i32 = @max(@as(i32, @intFromFloat(@round(x0))), 0);
        while (i < @min(@as(i32, @intFromFloat(@round(x1))), W)) : (i += 1) fb[@intCast(j * W + i)] = c;
    }
}
fn oval(cx: f32, cy: f32, rx: f32, ry: f32, c: u32) void {
    var j = @floor(cy - ry);
    while (j <= cy + ry) : (j += 1) {
        const d = (j + 0.5 - cy) / ry;
        if (d * d > 1) continue;
        const half = rx * @sqrt(1 - d * d);
        fill(cx - half, j, cx + half, j + 1, c);
    }
}

// Coordenadas del muñeco: dx desde su eje, up desde sus pies.
fn box(dx: f32, up: f32, w: f32, h: f32, c: u32) void {
    const s = scale();
    const left = if (face == .left) -(dx + w) else dx;
    const top = feet() - (up + y) * s;
    fill(px + left * s, top, px + (left + w) * s, top + h * s, c);
}
fn ball(dx: f32, up: f32, rx: f32, ry: f32, c: u32) void {
    const s = scale();
    const x = if (face == .left) -dx else dx;
    oval(px + x * s, feet() - (up + y) * s, rx * s, ry * s, c);
}

const ink = 0xff2a1a1a;
const coral = 0xff4f7aff;
const teal = 0xffc8d63a;
const sun = 0xff4ae0ff;
const skin = 0xff6f9fd9;
const hair = 0xff2b3f7a;
const pants = 0xff6a4a3f;
const white = 0xfff0f0f0;

fn legs() void {
    const air = y > 0;
    const stride = (walk / 8) % 2 == 1;
    const l: f32 = if (air) 4 else if (walk > 0 and stride) 3 else 0;
    const r: f32 = if (air) 2 else if (walk > 0 and !stride) 3 else 0;
    box(-9, 18, 7, 15 - l, pants);
    box(1, 18, 7, 15 - r, pants);
    box(-10, 4 + l, 10, 4, ink);
    box(1, 4 + r, 10, 4, ink);
}

fn side() void {
    legs();
    box(-14, 34, 5, 13, coral);
    box(-14, 21, 5, 4, skin);
    box(-12, 36, 22, 18, coral);
    box(-2, 36, 3, 16, teal);
    box(-10, 20, 19, 3, ink);
    box(-4, 39, 8, 4, skin);
    ball(0, 46, 8, 8, skin);
    box(-4, 42, 13, 4, hair);
    box(4, 41, 4, 1, ink);
    ball(-1, 51, 10, 10, ink);
    ball(-1, 51, 9, 9, coral);
    box(-1, 49, 12, 7, skin);
    box(4, 48, 2.5, 2.5, ink);
    box(-2, 52, 13, 3, teal);
    box(-10, 51, 8, 7, coral);
    box(-4, 44, 2, 6, ink);
    box(-8, 59, 12, 2, sun);
    box(4, 33, 11, 5, coral);
    box(15, 33, 4, 5, skin);
    box(17, 35, 9, 5, ink);
    if (flash > 0) ball(28, 33, 5, 5, sun);
}

fn front(behind: bool) void {
    legs();
    // brazos
    box(-16, 35, 5, 15, coral);
    box(-16, 20, 5, 4, skin);
    box(11, 35, 5, 11, coral);
    box(-11, 36, 22, 18, coral);
    box(-11, 20, 22, 3, ink);
    box(-4, 40, 8, 5, skin);
    if (behind) {
        ball(0, 50, 11, 11, ink);
        ball(0, 50, 10, 10, coral);
        box(-1.5, 60, 3, 16, sun);
        box(11, 27, 6, 7, ink);
        return;
    }
    box(-1, 36, 2, 16, teal); // cierre
    // casco, cara y barba
    ball(0, 50, 11, 11, ink);
    ball(0, 50, 10, 10, coral);
    ball(0, 47, 7.5, 8.5, skin);
    ball(0, 41.5, 6, 3.5, hair); // barba
    box(-3, 43, 6, 1.5, hair); // bigote
    box(-2, 41.5, 4, 1, ink); // boca
    box(-5.5, 51.5, 4, 1, hair); // cejas
    box(1.5, 51.5, 4, 1, hair);
    box(-5, 50, 3, 2.2, white); // ojos
    box(2, 50, 3, 2.2, white);
    box(-4, 50, 1.6, 2.2, ink);
    box(2.4, 50, 1.6, 2.2, ink);
    box(-0.7, 48, 1.4, 3, 0xff5a86c0); // nariz
    box(-9, 56, 18, 3.5, teal); // visera levantada
    box(-8, 60, 16, 2, sun);
    box(-9.5, 46, 1.5, 8, ink); // barboquejo
    box(8, 46, 1.5, 8, ink);
    // lanzachispas apuntando hacia ti
    box(10, 27, 7, 7, ink);
    ball(13.5, 23.5, 2, 2, if (flash > 0) sun else teal);
}

fn draw() void {
    fill(0, 0, W, 100, 0xff3a2226);
    oval(260, 36, 16, 16, 0xff5a4a6a);
    fill(0, 100, W, H, 0xff5c4a3a);
    fill(0, 100, W, 102, 0xff8ac27a);
    // líneas del suelo para que se note la profundidad
    for ([_]f32{ 108, 120, 138, 162 }) |line| fill(0, line, W, line + 1, 0xff6e5a48);
    oval(px, feet(), 13 * scale(), 2.5 * scale(), 0xff3f3228); // sombra

    switch (face) {
        .front => front(false),
        .back => front(true),
        .left, .right => side(),
    }
    for (shots) |slot| {
        if (slot) |s| {
            oval(s.x, s.y, s.r, s.r, sun);
            oval(s.x, s.y, s.r * 0.45, s.r * 0.45, white);
        }
    }
}
