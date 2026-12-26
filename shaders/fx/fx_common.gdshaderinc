// Shared by every machine effect. Flat tones and hard edges, like the drawn clouds.
//
// Each particle is one MultiMesh instance that is written ONCE, at birth. Its "transform" is
// really a packet of numbers, and the shader works out where it is now from its age:
//   column 0  velocity          column 1  birth, life, size
//   column 2  seed, kind, floor column 3  where it was born

uniform float now = 0.0;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
