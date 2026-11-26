# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [Unreleased]

## [0.1.0-dev.2] - 2026-11-27

### Changed

- Development and CI now track flutter_scene master `0e263beb`, which includes #443 (custom
  attributes), #502 (shorter shader compiles on ANGLE), and the fix for the crash on M3-class
  and newer GPUs ([bdero/flutter_scene#438](https://github.com/bdero/flutter_scene/pull/438)).
  The package still works with the published flutter_scene 0.23 and 0.24.

### Fixed

- Skinned meshes (hair, clothes, the body) no longer vanish when the hips travel away from the
  rest place (root motion) or the pose leaves the rest extent. flutter_scene culls a skinned
  primitive with bounds baked from its rest pose and glTF animations, which runtime poses never
  reach. `VrmAvatar.update` now fits each skinned primitive's bounds to the joints that move it,
  grown by the farthest vertex's distance from those joints (`VrmSkinnedBounds`). The example's
  `POSE=travel` shows it.
- glTF accessors of type `MAT4` (inverse bind matrices) are now read.
- Translucent unlit materials (`KHR_materials_unlit` with `alphaMode` `BLEND` or `MASK`) now
  blend. flutter_scene's importer left them opaque, so their transparent parts cut holes
  through the model and whatever was behind it.

### Added

- `VrmPortrait.bust` places a camera for a bust-up portrait of an avatar (top of the head to a
  little below the shoulders, from the front). `mise run portrait` uses it.
- `mise run portrait <file.vrm>...` takes a bust-up portrait of each model on a transparent
  background and writes it as a PNG (macOS), for avatar pickers and thumbnails.

## [0.1.0-dev.1] - 2026-09-29

### Fixed

- MToon no longer washes out on iOS: missing matcap and shading-shift textures now zero their
  factors instead of relying on the shader's `default_black` placeholder, which samples white
  on iOS with the pinned flutter_scene.
- Apps on flutter_scene 0.23 build again: the package's hook now creates the per-backend
  `flutter_scene_generated/` directories that pubspec.yaml lists (0.23 writes a flat tree).

### Changed

- Development and CI now pin flutter_scene `master` at `cff220e`, which applies glTF samplers
  (wrap and filter) to runtime-imported textures ([bdero/flutter_scene#430](https://github.com/bdero/flutter_scene/pull/430)).
- MToon reuses every texture the importer already uploaded (by glTF image) instead of
  decoding its own copy: on a VRoid sample, 116 ms instead of 300 ms of flutter_vrm's load
  time and 87 MB less memory on macOS.
- `VrmAvatar.fromImported` is now asynchronous (it builds MToon materials).
- `VrmAvatar.update` takes the drawing `camera` (optional) for screen-space outline widths.

### Added

- `VrmDocument` and `GlbContainer`: renderer-independent reading of VRM 1.0 meta, humanoid,
  expressions, and look-at (`package:flutter_vrm/vrm_schema.dart`).
- `VrmAvatar`: loads a `.vrm` into flutter_scene and maps glTF nodes and materials onto the
  imported model.
- `VrmHumanoidRig`: normalized humanoid bone rotations.
- `VrmExpressionManager`: expression weights with `isBinary` and overrides; morph target,
  material color (`color`, `emissionColor`), and texture transform binds.
- `VrmLookAt`: bone and expression look-at with range maps.
- `VrmAutoBlink`.
- MToon 1.0 materials (`assets/materials/*.fmat`, generated from `tool/mtoon_template.fmat`),
  compiled by the package's own build hook, with `VrmMToonLighting`. Textures honor the glTF
  sampler's wrap and filter modes.
- `VrmMaterialHandle`: material color and UV binds now drive MToon parameters as well as
  flutter_scene's standard materials.
- MToon outlines (inverted hull, world and screen coordinate widths, the width texture as a
  mask, `outlineColor` binds), normal maps, and `VrmAvatar.mtoonOutlineCount`.
- SpringBone (`VRMC_springBone`): `VrmSpringBoneDefinition` in the schema and
  `VrmSpringBoneSystem` (`avatar.springBones`), stepped by `VrmAvatar.update` after the pose.
- Node constraints (`VRMC_node_constraint`): `VrmNodeConstraint` in the schema and
  `VrmNodeConstraints` (`avatar.constraints`), run in dependency order after the pose.
- VRM Animation (`VRMC_vrm_animation`): `VrmAnimation` reads `.vrma` into normalized
  rotations, the hips position, expression, and look-at tracks (linear, step, and cubic
  spline); `VrmAnimationPlayer` plays it on an avatar. `VrmHumanoidRig.setHipsPosition`,
  `restModelPosition`, and `VrmHumanBone.parent`.
- Hit testing: `VrmAvatar.hitTest`, `VrmAvatar.hitTestAll`, and `VrmAvatar.contains`, with
  body-part capsules (`VrmHitShapes`) that follow the posed humanoid bones, and optionally the
  spring bone colliders. The head capsule reaches from the head bone to the top of the model's
  meshes (the POSITION accessors' bounds), so big-headed and chibi models are covered.
- Example viewer app and `mise run fetch-samples`. The example's `turn` pose swings the hips
  to show spring bones; `.vrma` assets play from the pose chips; taps report the body part,
  and `HITS=true` (or the switch) draws the hit capsules.
