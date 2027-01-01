# Fighter motion library

`fighter.tres` contains 18 sampled clips (198 Vector3 tracks). It is a Godot
4 `AnimationLibrary`, not a second skin, a movie or a downloaded game. Both
sets of source animations are **CC0 1.0 Universal**:
https://creativecommons.org/publicdomain/zero/1.0/

* Kay Lousberg, [KayKit: Adventurers Character Pack](https://kaylousberg.itch.io/kaykit-adventurers),
  free version 1.0. [Knight.glb at the pinned revision](https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0/blob/672074b73ba276876a19e8816ecdc5241817ab47/addons/kaykit_character_pack_adventures/Characters/gltf/Knight.glb)
  and [author's license](https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0/blob/672074b73ba276876a19e8816ecdc5241817ab47/LICENSE.txt).
  Git blob `717b56ca2b5ff5392679774725201ba03a3eefab`. The mesh, accessories,
  materials and rig are not included here. Source names are preserved:
  `1H_Melee_Attack_{Slice_Horizontal,Slice_Diagonal,Chop,Stab}`,
  `2H_Melee_Attack_{Slice,Chop,Stab}`, `Dualwield_Melee_Attack_{Slice,Chop}`,
  `Block_Attack`, `Block`, `Block_Hit`, `Hit_A`, `Hit_B`, `Dodge_Left`, `Dodge_Right`.
* VibeAssets `cy69g7t2a0` (walk) and `vb5npv0n6u` (run), the two CC0
  files already distributed in `assets/models/cc0/characters/anim_{walk,run}.glb`.
  The exact clips are `Armature|walking_man|baselayer` and
  `Armature|running|baselayer`. All three input SHA-256 digests are
  enforced by `tools/import/prepare_motion.py`.

Run from the project root with Python 3, NumPy, SciPy and the GitHub CLI:

```sh
python3 tools/import/prepare_motion.py
python3 tools/import/prepare_motion.py --check
godot --headless --fixed-fps 60 --script res://tests/test_motion_library.gd
godot --fixed-fps 60 --audio-driver Dummy --resolution 384x384 --script res://tests/render_motion_library.gd -- /tmp/eb-motion.png
```

Pass `--knight /path/to/Knight.glb` to either Python invocation to work
offline with the pinned file. No asset download, importer or Python is needed
by the game. `--check` rebuilds in memory and compares every output byte.
The last command needs a GPU viewport. The rows are walk, sprint, sword
return, left-hand knife, two-handed thrust, shield drive and player backhand.

The importer evaluates the source hierarchy in glTF space at the original
30 Hz keys. The axes are +Y up, +Z forward and the fighter's right is −X.
It keeps root displacement, trunk and hip angles, both upper and lower arm
directions, both shoulder-to-palm vectors in arm lengths, and the two hand
slot axes. For locomotion the final two channels per limb are ankle travel in
leg lengths and toe pitch / knee direction. `metadata/beats` holds draw,
strike and follow-through landmarks in **source seconds**. Retiming and
constraint solving happen in `src/characters/`: the game controls the action
clock, reach, active foot, weapon grip, shield and contact point. These
tracks are sampled by semantic index, not played against named scene nodes.
