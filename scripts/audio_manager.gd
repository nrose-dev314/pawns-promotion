extends Node

# =====================================================================
#  Pawn's Promotion - audio_manager.gd
#  Sound effects and background music. main.gd adds one of these as a child
#  and tells it which music track the current screen wants.
#  Sound: res://audio/*.ogg (missing files are just silent).
# =====================================================================

const SFX_VOICES = 10            # how many sounds can overlap at once
const SFX_VOLUME_DB = {          # per-sound loudness tweaks
	"select": -4.0, "move": -3.0, "enemy_move": -6.0, "enemy_hit": -4.0,
	"player_defeated": -2.0,
}
var sfx_cache = {}
var sfx_players: Array = []
var sfx_next = 0
var muted = false


func _ready() -> void:
	for i in SFX_VOICES:
		var p = AudioStreamPlayer.new()
		add_child(p)
		sfx_players.append(p)
	music_player = AudioStreamPlayer.new()
	# Stream music instead of letting the web build decode each whole song into memory up front.
	# A 5-minute track decoded that way is about 100 MB, which froze or crashed phones between levels.
	music_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(music_player)


## Loads a sound once and keeps it cached (null if the file is missing).
func sfx(name: String) -> AudioStream:
	if not sfx_cache.has(name):
		var path = "res://audio/%s.ogg" % name
		sfx_cache[name] = load(path) if ResourceLoader.exists(path) else null
	return sfx_cache[name]


## Plays a sound effect by file name (res://audio/<name>.ogg).
func play_sfx(name: String, pitch: float = 1.0) -> void:
	var stream = sfx(name)
	if muted or stream == null or sfx_players.is_empty():
		return
	var p: AudioStreamPlayer = sfx_players[sfx_next]
	sfx_next = (sfx_next + 1) % sfx_players.size()
	p.stream = stream
	p.pitch_scale = pitch
	p.volume_db = SFX_VOLUME_DB.get(name, 0.0)
	p.play()


## Plays a sound effect after a delay in seconds.
func play_sfx_later(name: String, delay: float, pitch: float = 1.0) -> void:
	await get_tree().create_timer(delay).timeout
	play_sfx(name, pitch)


# ---------- Background music (res://audio/music_*.ogg, loops) ----------
# A missing track falls back to the next name in its list (or silence)
const MUSIC_FALLBACKS = {
	"music_lobby": ["music_lobby"],
	"music_battle_stone": ["music_battle_stone"],
	"music_battle_wood": ["music_battle_wood", "music_battle_stone"],
	"music_battle_slate": ["music_battle_slate", "music_battle_stone"],
	"music_boss_king": ["music_boss_king", "music_battle_stone"],
	"music_boss_secret": ["music_boss_secret"],
	"music_credits": ["music_credits", "music_boss_king"],  # drop in music_credits.ogg to replace
}
const MUSIC_LOOP_START = {"music_boss_secret": 39.72}  # skip the intro when it loops
const MUSIC_DB = -8.0           # music sits under the sound effects
const MUSIC_TRACK_DB = {"music_credits": 5.0}  # louder: it's the reward, not background
const MUSIC_FADE = 0.8          # seconds to fade between tracks
var music_player: AudioStreamPlayer
var music_track = ""            # what is playing (or fading in) now
var music_tween: Tween


func music_stream(track: String) -> AudioStream:
	for name in MUSIC_FALLBACKS.get(track, [track]):
		var stream = sfx(name)
		if stream != null:
			if stream is AudioStreamOggVorbis:
				stream.loop = true
				stream.loop_offset = MUSIC_LOOP_START.get(name, 0.0)
			return stream
	return null


## Fades to the track the current screen wants ("" = silence)
func update_music(wanted: String) -> void:
	var track = "" if muted else wanted
	if track == music_track or music_player == null:
		return
	music_track = track
	var stream = music_stream(track) if track != "" else null
	if stream != null and stream == music_player.stream and music_player.playing:
		return  # e.g. two tracks that fall back to the same file: keep playing
	if music_tween != null:
		music_tween.kill()
	music_tween = create_tween()
	if music_player.playing:
		music_tween.tween_property(music_player, "volume_db", -40.0, MUSIC_FADE * 0.6)
	music_tween.tween_callback(swap_music.bind(stream))
	if stream != null:
		music_tween.tween_property(music_player, "volume_db", MUSIC_DB + MUSIC_TRACK_DB.get(track, 0.0), MUSIC_FADE)


func swap_music(stream: AudioStream) -> void:
	music_player.stop()
	music_player.stream = stream
	if stream != null:
		music_player.volume_db = -40.0
		music_player.play()


## Stops every voice currently playing this sound effect.
func stop_sfx(name: String) -> void:
	var stream = sfx(name)
	for p in sfx_players:
		if stream != null and p.stream == stream:
			p.stop()


## M key: turns all sound and music off or back on. Returns the new muted state.
func toggle_mute() -> bool:
	muted = not muted
	if muted:
		for p in sfx_players:
			p.stop()
	return muted
