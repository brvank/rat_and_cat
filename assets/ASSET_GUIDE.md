# Asset Drop-In Guide (Rat & Cat)

The project runs with procedural placeholder meshes and synthesized audio out of the box, and automatically loads real 3D models, animations, props, and audio when placed in the paths below.

## 1. Animated Characters
Place rigged character scenes (`.tscn` / `.scn`) or imported models (`.glb` / `.gltf` / `.fbx`) at:
- `res://assets/models/characters/rat.glb` (or `rat.tscn`)
- `res://assets/models/characters/cat.glb` (or `cat.tscn`)

Or assign `custom_model_scene` / `custom_model_path` on `RatCharacter` / `CatCharacter`.

### Supported Animation Clip Names (`AnimationPlayer` or `AnimationTree`)
`CharacterAnimator` automatically detects `AnimationPlayer` and crossfades between these 6 required states (case-insensitive, with common aliases):
- `idle` (aliases: `breathe`, `stand`)
- `walking` (aliases: `walk`, `sneak`, `patrol`)
- `running` (aliases: `run`, `sprint`, `chase`, `gallop`)
- `jumping` (aliases: `jump`, `leap`, `air`)
- `lunge` (aliases: `pounce`, `attack`, `bite`)
- `climbing` (aliases: `climb`)

Optional bonus clips if your rig includes them:
- `squeeze` (or `crouch`, `crawl`)
- `chew` (or `gnaw`)
- `windup` / `recovery`

You can also remap custom clip names via `animation_overrides` on `RatCharacter` / `CatCharacter`.
Orient forward along `-Z` (standard Godot character facing).

## 2. Props & Clutter
Drop `.glb` / `.gltf` / `.tscn` files matching node names into:
- `res://assets/models/props/<prop_name>.glb` (e.g. `fridge.glb`, `diningtable.glb`, `workbench.glb`)
- Clutter kinds: `clutter_cup.glb`, `clutter_marble.glb`, `clutter_utensil.glb`, `clutter_book.glb`, `clutter_ball.glb`

The existing physics colliders remain intact while the visual mesh is swapped cleanly.

## 3. Music & Sound Effects (`.ogg`, `.wav`, `.mp3`)
Drop custom audio streams to override any synthesized track:
- **Music loops** in `res://assets/audio/music/`:
  - `music_menu.ogg`, `music_stealth.ogg`, `music_chase.ogg`, `music_hurry.ogg`
- **SFX** in `res://assets/audio/sfx/`:
  - `ping`, `pounce`, `miss`, `chew`, `unlock`, `clutter`, `bounce`, `creak`
  - `step_rat`, `step_cat`, `rat_jump`, `cat_jump`, `land_soft`, `land_heavy`, `squeeze`, `climb`
  - `catch`, `escape`, `rescue`, `win`, `lose`, `warning`, `countdown`, `ui_click`, `ui_confirm`, `pause`
