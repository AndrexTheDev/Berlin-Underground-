class_name AcousticPresets
extends RefCounted
## Reine Daten-Presets & Uebergangsmathematik fuer das Berliner Raumakustik-System.
##
## Liefert je akustischer Zone (offene Strasse, Haeuserschlucht, Park/Wald,
## Innenraum/Spaeti, Club-Halle, U-Bahn-Tunnel) kalibrierte DSP-Parameter fuer
## Tiefpassfilter, Hall (`AudioEffectReverb`), Slapback-Delay (`AudioEffectDelay`)
## und Daempfung von Aussenwelt/Stadtgrundbett beim Uebertritt ueber eine Tuer.

const PRESETS: Dictionary = {
	"outdoor_open": {
		"reverb_enabled": false,
		"room_size": 0.20,
		"damping": 0.65,
		"predelay_msec": 12.0,
		"wet": 0.05,
		"delay_enabled": false,
		"delay_tap1_ms": 55.0,
		"delay_tap1_db": -22.0,
		"delay_tap2_ms": 120.0,
		"delay_tap2_db": -28.0,
		"interior_lpf_hz": 18500.0,
		"exterior_lpf_hz": 19500.0,
		"exterior_gain_db": 0.0,
		"ambience_lpf_hz": 16500.0,
		"ambience_gain_db": 0.0,
		"club_lpf_hz": 320.0,
		"club_gain_db": -6.0,
	},
	"street_canyon": {
		"reverb_enabled": true,
		"room_size": 0.48,
		"damping": 0.48,
		"predelay_msec": 22.0,
		"wet": 0.16,
		"delay_enabled": true,
		"delay_tap1_ms": 68.0,
		"delay_tap1_db": -15.5,
		"delay_tap2_ms": 142.0,
		"delay_tap2_db": -22.0,
		"interior_lpf_hz": 17500.0,
		"exterior_lpf_hz": 17500.0,
		"exterior_gain_db": 0.0,
		"ambience_lpf_hz": 14500.0,
		"ambience_gain_db": -0.5,
		"club_lpf_hz": 320.0,
		"club_gain_db": -6.0,
	},
	"rural_forest": {
		"reverb_enabled": true,
		"room_size": 0.36,
		"damping": 0.78,
		"predelay_msec": 16.0,
		"wet": 0.11,
		"delay_enabled": false,
		"delay_tap1_ms": 80.0,
		"delay_tap1_db": -24.0,
		"delay_tap2_ms": 165.0,
		"delay_tap2_db": -30.0,
		"interior_lpf_hz": 15000.0,
		"exterior_lpf_hz": 14200.0,
		"exterior_gain_db": -0.5,
		"ambience_lpf_hz": 11500.0,
		"ambience_gain_db": -2.0,
		"club_lpf_hz": 280.0,
		"club_gain_db": -9.0,
	},
	"room_interior": {
		"reverb_enabled": true,
		"room_size": 0.34,
		"damping": 0.62,
		"predelay_msec": 18.0,
		"wet": 0.24,
		"delay_enabled": false,
		"delay_tap1_ms": 42.0,
		"delay_tap1_db": -18.0,
		"delay_tap2_ms": 95.0,
		"delay_tap2_db": -24.0,
		"interior_lpf_hz": 18500.0,
		"exterior_lpf_hz": 720.0,
		"exterior_gain_db": -10.5,
		"ambience_lpf_hz": 680.0,
		"ambience_gain_db": -13.5,
		"club_lpf_hz": 420.0,
		"club_gain_db": -10.0,
	},
	"club_interior": {
		"reverb_enabled": true,
		"room_size": 0.78,
		"damping": 0.36,
		"predelay_msec": 34.0,
		"wet": 0.42,
		"delay_enabled": true,
		"delay_tap1_ms": 92.0,
		"delay_tap1_db": -14.0,
		"delay_tap2_ms": 185.0,
		"delay_tap2_db": -21.0,
		"interior_lpf_hz": 18000.0,
		"exterior_lpf_hz": 480.0,
		"exterior_gain_db": -14.0,
		"ambience_lpf_hz": 420.0,
		"ambience_gain_db": -18.0,
		"club_lpf_hz": 19500.0,
		"club_gain_db": 0.0,
	},
	"underground_tunnel": {
		"reverb_enabled": true,
		"room_size": 0.90,
		"damping": 0.24,
		"predelay_msec": 46.0,
		"wet": 0.54,
		"delay_enabled": true,
		"delay_tap1_ms": 118.0,
		"delay_tap1_db": -10.5,
		"delay_tap2_ms": 236.0,
		"delay_tap2_db": -17.5,
		"interior_lpf_hz": 16500.0,
		"exterior_lpf_hz": 390.0,
		"exterior_gain_db": -16.5,
		"ambience_lpf_hz": 360.0,
		"ambience_gain_db": -19.5,
		"club_lpf_hz": 260.0,
		"club_gain_db": -14.0,
	},
}


static func preset_for(zone_id: String) -> Dictionary:
	return (PRESETS.get(zone_id, PRESETS["outdoor_open"]) as Dictionary).duplicate()


static func blend_presets(base_id: String, target_id: String, weight: float) -> Dictionary:
	var a: Dictionary = preset_for(base_id)
	var b: Dictionary = preset_for(target_id)
	var t: float = clampf(weight, 0.0, 1.0)
	if t <= 0.001:
		return a
	if t >= 0.999:
		return b
	var out: Dictionary = {}
	for k: Variant in a.keys():
		var key: String = String(k)
		var va: Variant = a[k]
		var vb: Variant = b.get(key, va)
		if va is bool:
			out[key] = (vb as bool) if t >= 0.25 else (va as bool)
		elif va is float or va is int:
			out[key] = lerpf(float(va), float(vb), t)
		else:
			out[key] = vb
	return out
