## Where the sun or moon stands and what colour everything is, by hour. From the web
## version's DayNight.js. Pure functions, no Node types.
class_name DayCycle
extends RefCounted

const SEGMENTS := 16
## [hour, overhead, horizon]
const SKY: Array[Array] = [
	[0.0, "060b16", "101d33"], [4.5, "0a1426", "16263f"], [5.8, "33405f", "8a6a72"], [6.8, "6f8fb0", "eab088"],
	[8.5, "6d9cc4", "c4d6da"], [16.0, "6d9cc4", "c4d6da"], [17.6, "5d7296", "eb9a62"], [19.2, "26284a", "6a4a62"],
	[20.5, "0c1528", "182844"], [24.0, "060b16", "101d33"]]


## Middle of a segment, on a clock whose day (segments 0 to 7) runs from 6 to 18.
static func hour_of(segment: int) -> float:
	return fposmod(6.0 + (segment + 0.5) * 24.0 / SEGMENTS, 24.0)


## {direction: to the light, colour, energy, ambient, ambient_energy, zenith, horizon,
## day: 0 to 1}. One light for sun and moon, so that shadows are paid for once.
static func at(hour: float) -> Dictionary:
	hour = fposmod(hour, 24.0)
	var angle := (hour - 6.0) / 12.0 * PI
	var up := sin(angle)
	var day := smoothstep(-0.12, 0.25, up)
	var out := {day = day}
	if up > -0.05:
		out.direction = Vector3(cos(angle) * 0.85, maxf(up, 0.08), 0.45).normalized()
		out.colour = Color("ff9a5a").lerp(Color("fff1d8"), smoothstep(0.0, 0.5, up))
		out.energy = smoothstep(-0.05, 0.2, up)
	else:
		out.direction = Vector3(-cos(angle) * 0.6, maxf(-up, 0.25), -0.5).normalized()
		out.colour = Color("9fb4ff")
		out.energy = 0.22 * smoothstep(0.05, 0.3, -up)
	out.ambient = Color("33456f").lerp(Color(0.55, 0.58, 0.62), day)
	out.ambient_energy = lerpf(0.4, 0.75, day)
	for i in range(1, SKY.size()):
		if hour <= SKY[i][0]:
			var k: float = inverse_lerp(SKY[i - 1][0], SKY[i][0], hour)
			out.zenith = Color(SKY[i - 1][1]).lerp(Color(SKY[i][1]), k)
			out.horizon = Color(SKY[i - 1][2]).lerp(Color(SKY[i][2]), k)
			break
	return out
