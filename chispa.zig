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

const Shot = struct { x: f32, z: f32, h: f32, dx: f32, dz: f32, life: u32 };
var shots: [8]?Shot = @splat(null);

// Enemigos: nunca hacen daño, solo rebotan contra ti.
// 0 dron, 1 saltarín, 2 blindado (3 golpes), 3 veloz en zigzag
const Enemy = struct { x: f32, z: f32, kind: u32, hp: u32, push: f32 = 0, age: u32 = 0, hurt: u32 = 0 };
var enemies: [7]?Enemy = @splat(null);
const Burst = struct { x: f32, y: f32, s: f32, t: u32 };
var bursts: [4]?Burst = @splat(null);
var points: u32 = 0;
var sounds: u32 = 0; // 1 disparo, 2 salto, 4 acierto, 8 rebote
var spawn_in: u32 = 90;
var seed: u32 = 0x2f6b9d1;
var tick: u32 = 0;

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

fn scaleAt(d: f32) f32 {
    return 1 + d * 1.75;
}
fn feetAt(d: f32) f32 {
    return 112 + d * 64;
}
fn scale() f32 {
    return scaleAt(z);
}
fn feet() f32 {
    return feetAt(z);
}

export fn score() u32 {
    return points;
}
export fn take_sounds() u32 {
    defer sounds = 0;
    return sounds;
}
export fn add_enemy(x: f32, d: f32, kind: u32) void {
    for (&enemies) |*slot| {
        if (slot.* != null) continue;
        slot.* = .{ .x = x, .z = d, .kind = kind % 4, .hp = if (kind % 4 == 2) 3 else 1 };
        return;
    }
}
export fn level() u32 {
    return @min(1 + points / 10, 5);
}
fn count() u32 {
    var n: u32 = 0;
    for (enemies) |e| n += @intFromBool(e != null);
    return n;
}
// altura del centro del enemigo sobre su suelo
fn altitude(e: Enemy) f32 {
    const a: f32 = @floatFromInt(e.age);
    return switch (e.kind) {
        0 => 33,
        1 => 10 + @abs(@sin(a * 0.05)) * 58,
        2 => 26,
        else => 36 + @sin(a * 0.09) * 14,
    };
}
fn random() u32 {
    seed ^= seed << 13;
    seed ^= seed >> 17;
    seed ^= seed << 5;
    return seed;
}

export fn shoot() void {
    if (cooldown > 0) return;
    const s = scale();
    for (&shots) |*slot| {
        if (slot.* != null) continue;
        const h = y + 33;
        slot.* = switch (face) {
            .right => .{ .x = px + 28 * s, .z = z, .h = h, .dx = 5, .dz = 0, .life = 70 },
            .left => .{ .x = px - 28 * s, .z = z, .h = h, .dx = -5, .dz = 0, .life = 70 },
            // de frente la chispa viene hacia ti; de espaldas se aleja
            .front => .{ .x = px + 14 * s, .z = z, .h = h, .dx = 0, .dz = 0.03, .life = 35 },
            .back => .{ .x = px + 14 * s, .z = z, .h = h, .dx = 0, .dz = -0.03, .life = 35 },
        };
        cooldown = 10;
        flash = 6;
        sounds |= 1;
        return;
    }
}

fn updateEnemies() void {
    const lv = level();
    spawn_in -|= 1;
    if (spawn_in == 0) {
        if (count() < 2 + lv) {
            const side_x: f32 = if (random() & 1 == 0) -20 else W + 20;
            // cada nivel desbloquea un tipo nuevo
            add_enemy(side_x, @as(f32, @floatFromInt(random() % 100)) / 100, random() % @min(lv, 4));
        }
        spawn_in = 95 - lv * 10 + random() % 50;
    }
    const boost = 1 + @as(f32, @floatFromInt(lv - 1)) * 0.12;
    for (&enemies) |*slot| {
        if (slot.*) |*e| {
            e.age +%= 1;
            e.hurt -|= 1;
            if (e.push != 0) {
                e.x += e.push;
                e.push *= 0.93;
                if (@abs(e.push) < 0.4) e.push = 0;
            } else {
                const speed: f32 = switch (e.kind) {
                    0 => 0.7,
                    1 => 0.55,
                    2 => 0.35,
                    else => 1.5,
                };
                e.x += (if (e.x < px) speed else -speed) * boost;
                const zig: f32 = if (e.kind == 3 and (e.age / 40) % 2 == 0) -0.008 else 0.004;
                e.z += if (e.z < z) zig else -zig;
                e.z = @min(@max(e.z, 0), 1);
            }
            // rebote: te toca y se aleja, sin daño
            if (e.push == 0 and @abs(e.x - px) < 16 * scale() and @abs(e.z - z) < 0.15 and y < altitude(e.*)) {
                e.push = if (e.x < px) -6 else 6;
                sounds |= 8;
            }
        }
    }
}

fn hits() void {
    for (&shots) |*shot_slot| {
        const s = shot_slot.* orelse continue;
        for (&enemies) |*enemy_slot| {
            var e = enemy_slot.* orelse continue;
            const k = scaleAt(e.z);
            if (@abs(s.x - e.x) > 12 * k or @abs(s.z - e.z) > 0.22 or @abs(s.h - altitude(e)) > 30) continue;
            shot_slot.* = null;
            e.hp -= 1;
            if (e.hp > 0) {
                e.hurt = 8;
                e.push = if (s.x < e.x) 2 else -2;
                enemy_slot.* = e;
                sounds |= 8;
                break;
            }
            const before = level();
            const value: u32 = switch (e.kind) {
                0 => 1,
                2 => 3,
                else => 2,
            };
            bursts[points % bursts.len] = .{ .x = e.x, .y = feetAt(e.z) - altitude(e) * k, .s = k, .t = 18 };
            points += value;
            sounds |= 4;
            enemy_slot.* = null;
            if (level() > before) {
                sounds |= 16;
                spawn_in = 40;
            }
            break;
        }
    }
}

export fn step() void {
    if (buffer > 0 and y == 0) {
        vy = 5.6;
        sounds |= 2;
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
    tick +%= 1;
    for (&shots) |*slot| {
        if (slot.*) |*s| {
            s.x += s.dx;
            s.z += s.dz;
            s.life -= 1;
            if (s.life == 0 or s.x < -20 or s.x > W + 20 or s.z < -0.3 or s.z > 1.3) slot.* = null;
        }
    }
    updateEnemies();
    hits();
    for (&bursts) |*slot| {
        if (slot.*) |*b| {
            b.t -= 1;
            if (b.t == 0) slot.* = null;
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

fn enemy(e: Enemy) void {
    const k = scaleAt(e.z);
    const cy = feetAt(e.z) - altitude(e) * k;
    const x = e.x;
    const flip: f32 = if ((e.age / 3) % 2 == 0) 9 else 4;
    oval(x, feetAt(e.z), 7 * k, 1.5 * k, 0xff3f3228); // sombra
    switch (e.kind) {
        0 => { // dron con hélice
            fill(x - 0.7 * k, cy - 11 * k, x + 0.7 * k, cy - 7 * k, ink);
            fill(x - flip * k, cy - 12 * k, x + flip * k, cy - 10.5 * k, white);
            oval(x, cy, 10 * k, 8 * k, ink);
            oval(x, cy, 8.5 * k, 6.5 * k, 0xff9a4fb0);
            oval(x, cy - 0.5 * k, 4 * k, 3.5 * k, white);
            oval(x, cy - 0.5 * k, 2 * k, 2 * k, ink);
        },
        1 => { // saltarín: bola verde sobre un resorte
            for ([_]f32{ 7, 10, 13 }) |d| fill(x - 4 * k, cy + d * k, x + 4 * k, cy + (d + 1.2) * k, white);
            oval(x, cy, 9 * k, 8 * k, ink);
            oval(x, cy, 7.5 * k, 6.5 * k, 0xff5ad07a);
            fill(x - 4 * k, cy - 3 * k, x - 1.5 * k, cy, ink);
            fill(x + 1.5 * k, cy - 3 * k, x + 4 * k, cy, ink);
        },
        2 => { // blindado: caja con orugas y una luz por golpe que le queda
            const body: u32 = if (e.hurt > 0) white else 0xff8a8f9a;
            fill(x - 13 * k, cy - 11 * k, x + 13 * k, cy + 9 * k, ink);
            fill(x - 11.5 * k, cy - 9.5 * k, x + 11.5 * k, cy + 7.5 * k, body);
            fill(x - 8 * k, cy - 6 * k, x + 8 * k, cy - 1 * k, ink);
            var i: u32 = 0;
            while (i < e.hp) : (i += 1) oval(x + (@as(f32, @floatFromInt(i)) - 1) * 5 * k, cy + 3.5 * k, 1.8 * k, 1.8 * k, sun);
            oval(x - 8 * k, cy + 12 * k, 4 * k, 4 * k, ink);
            oval(x + 8 * k, cy + 12 * k, 4 * k, 4 * k, ink);
        },
        else => { // veloz: rombo turquesa con alas
            fill(x - (flip + 6) * k, cy - 1 * k, x + (flip + 6) * k, cy + 1 * k, white);
            var i: f32 = -7;
            while (i < 7) : (i += 1) {
                const half = (7 - @abs(i)) * k;
                fill(x - half, cy + i * k, x + half, cy + (i + 1) * k, teal);
            }
            oval(x, cy, 2.2 * k, 2.2 * k, ink);
        },
    }
}
fn spark(s: Shot) void {
    const k = scaleAt(s.z);
    const cy = feetAt(s.z) - s.h * k;
    oval(s.x, cy, 3 * k, 3 * k, sun);
    oval(s.x, cy, 1.4 * k, 1.4 * k, white);
}
// lo que está detrás del jugador se dibuja antes, lo de delante después
fn world(near: bool) void {
    for (enemies) |slot| {
        if (slot) |e| if ((e.z > z) == near) enemy(e);
    }
    for (shots) |slot| {
        if (slot) |s| if ((s.z >= z) == near) spark(s);
    }
}

const Theme = struct { sky: u32, orb: u32, ground: u32, edge: u32, line: u32 };
const themes = [5]Theme{
    .{ .sky = 0xff3a2226, .orb = 0xff5a4a6a, .ground = 0xff5c4a3a, .edge = 0xff8ac27a, .line = 0xff6e5a48 }, // noche
    .{ .sky = 0xff5a3a6a, .orb = 0xff4aa0ff, .ground = 0xff3a3a5a, .edge = 0xff4a9ae0, .line = 0xff4a4a70 }, // atardecer
    .{ .sky = 0xff2a3a14, .orb = 0xffb0e0c0, .ground = 0xff203018, .edge = 0xff60c080, .line = 0xff304428 }, // selva
    .{ .sky = 0xff6a4a2a, .orb = 0xfff0f0f0, .ground = 0xff907a60, .edge = 0xfff0e8d8, .line = 0xffa89478 }, // hielo
    .{ .sky = 0xff101030, .orb = 0xff3050d0, .ground = 0xff18182c, .edge = 0xff2060ff, .line = 0xff2a2a50 }, // volcán
};

fn draw() void {
    const theme = themes[level() - 1];
    fill(0, 0, W, 100, theme.sky);
    oval(260, 36, 16, 16, theme.orb);
    fill(0, 100, W, H, theme.ground);
    fill(0, 100, W, 102, theme.edge);
    // líneas del suelo para que se note la profundidad
    for ([_]f32{ 108, 120, 138, 162 }) |line| fill(0, line, W, line + 1, theme.line);
    oval(px, feet(), 13 * scale(), 2.5 * scale(), 0xff3f3228); // sombra

    world(false);
    switch (face) {
        .front => front(false),
        .back => front(true),
        .left, .right => side(),
    }
    world(true);
    for (bursts) |slot| {
        if (slot) |b| {
            const r = @as(f32, @floatFromInt(18 - b.t)) * 1.2 * b.s;
            const size = 1.5 * b.s;
            for ([_][2]f32{ .{ 1, 0 }, .{ -1, 0 }, .{ 0, 1 }, .{ 0, -1 }, .{ 0.7, 0.7 }, .{ -0.7, 0.7 }, .{ 0.7, -0.7 }, .{ -0.7, -0.7 } }) |dir| {
                oval(b.x + dir[0] * r, b.y + dir[1] * r, size, size, sun);
            }
        }
    }
}
