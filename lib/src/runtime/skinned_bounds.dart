import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import '../schema/gltf_accessor.dart';

class _PrimitiveBounds {
  _PrimitiveBounds(this.geometry, this.joints, this.margin);

  final Geometry geometry;

  /// Skin joint slots that carry weight in this primitive.
  final List<int> joints;

  /// The farthest any vertex lies from a joint that moves it (rest pose).
  final double margin;
}

class _SkinnedNode {
  _SkinnedNode(this.node, this.joints, this.primitives);

  final Node node;

  /// The skin's joint nodes, by slot.
  final List<Node?> joints;
  final List<_PrimitiveBounds> primitives;
}

/// Keeps the culling bounds of skinned meshes around the posed skeleton.
///
/// flutter_scene bakes a skinned primitive's bounds at import time from its
/// rest pose and the glTF animations. A VRM is posed at runtime instead, so
/// once the hips travel (root motion) or the body leaves its rest extent,
/// those bounds stay behind and the mesh is culled while still on screen.
///
/// Each frame, [update] sets every skinned primitive's bounds to the box of
/// the joints that move it, grown by [_PrimitiveBounds.margin]. With linear
/// blend skinning a vertex lies within that margin of the joints weighting
/// it, so the box covers the posed mesh while joints keep their scale.
class VrmSkinnedBounds {
  VrmSkinnedBounds._(this._nodes);

  /// Reads each skinned primitive's positions, joints, and weights from the
  /// GLB [binary] chunk. Primitives whose data cannot be read keep the bounds
  /// flutter_scene gave them.
  factory VrmSkinnedBounds(
    Map<String, dynamic> gltf,
    Uint8List? binary,
    List<Node?> gltfNodes,
  ) {
    final nodes = (gltf['nodes'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final meshes = (gltf['meshes'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final skins = (gltf['skins'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final out = <_SkinnedNode>[];
    for (var i = 0; i < nodes.length && i < gltfNodes.length; i++) {
      final skinIndex = nodes[i]['skin'] as int?;
      final meshIndex = nodes[i]['mesh'] as int?;
      final node = gltfNodes[i];
      final mesh = node?.mesh;
      if (skinIndex == null ||
          meshIndex == null ||
          node == null ||
          mesh == null ||
          skinIndex >= skins.length ||
          meshIndex >= meshes.length) {
        continue;
      }
      final skin = skins[skinIndex];
      final jointNodes = (skin['joints'] as List? ?? const []).cast<int>();
      final bindPositions = _bindPositions(
        gltf,
        binary,
        skin['inverseBindMatrices'] as int?,
        jointNodes.length,
      );
      final prims = (meshes[meshIndex]['primitives'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      final bounds = <_PrimitiveBounds>[];
      // Outline hulls are appended after the glTF primitives and share their
      // geometry, so the first prims.length entries are the glTF ones.
      for (var p = 0; p < prims.length && p < mesh.primitives.length; p++) {
        final b = _primitiveBounds(
          gltf,
          binary,
          prims[p],
          mesh.primitives[p].geometry,
          bindPositions,
        );
        if (b != null) bounds.add(b);
      }
      if (bounds.isEmpty) continue;
      out.add(
        _SkinnedNode(node, [
          for (final j in jointNodes)
            j < gltfNodes.length ? gltfNodes[j] : null,
        ], bounds),
      );
    }
    return VrmSkinnedBounds._(out);
  }

  final List<_SkinnedNode> _nodes;

  /// The number of skinned primitives kept up to date.
  int get primitiveCount =>
      _nodes.fold(0, (n, node) => n + node.primitives.length);

  final Vector3 _p = Vector3.zero();

  /// Fits every skinned primitive's bounds to the current pose. Call after
  /// the pose (humanoid, constraints, spring bones) is applied.
  void update() {
    for (final skinned in _nodes) {
      final toNode = Matrix4.inverted(skinned.node.globalTransform);
      final positions = <int, Vector3>{};
      for (final prim in skinned.primitives) {
        var minX = double.infinity, minY = double.infinity;
        var minZ = double.infinity;
        var maxX = double.negativeInfinity, maxY = double.negativeInfinity;
        var maxZ = double.negativeInfinity;
        for (final slot in prim.joints) {
          final p = positions.putIfAbsent(slot, () {
            final joint = skinned.joints[slot];
            if (joint == null) return Vector3.zero();
            _p.setFrom(joint.globalTransform.getTranslation());
            return toNode.transform3(_p.clone());
          });
          minX = math.min(minX, p.x);
          minY = math.min(minY, p.y);
          minZ = math.min(minZ, p.z);
          maxX = math.max(maxX, p.x);
          maxY = math.max(maxY, p.y);
          maxZ = math.max(maxZ, p.z);
        }
        final m = prim.margin;
        final box = Aabb3.minMax(
          Vector3(minX - m, minY - m, minZ - m),
          Vector3(maxX + m, maxY + m, maxZ + m),
        );
        prim.geometry.setLocalBounds(
          box,
          Sphere.centerRadius(box.center, (box.max - box.min).length / 2),
        );
      }
    }
  }

  /// The rest (bind) position of each joint in the mesh's space: the
  /// translation of its inverse bind matrix's inverse. Identity matrices
  /// (no accessor) put every joint at the origin, as the spec says.
  static List<Vector3> _bindPositions(
    Map<String, dynamic> gltf,
    Uint8List? binary,
    int? accessor,
    int count,
  ) {
    final data = accessor == null
        ? null
        : readGltfAccessor(gltf, binary, accessor);
    return [
      for (var j = 0; j < count; j++)
        if (data == null || data.length < (j + 1) * 16)
          Vector3.zero()
        else
          Matrix4.inverted(
            Matrix4.zero()..copyFromArray(data, j * 16),
          ).getTranslation(),
    ];
  }

  static _PrimitiveBounds? _primitiveBounds(
    Map<String, dynamic> gltf,
    Uint8List? binary,
    Map<String, dynamic> primitive,
    Geometry geometry,
    List<Vector3> bindPositions,
  ) {
    final attributes = (primitive['attributes'] as Map? ?? const {})
        .cast<String, dynamic>();
    final pos = attributes['POSITION'] as int?;
    final jnt = attributes['JOINTS_0'] as int?;
    final wgt = attributes['WEIGHTS_0'] as int?;
    if (pos == null || jnt == null || wgt == null) return null;
    final positions = readGltfAccessor(gltf, binary, pos);
    final joints = readGltfAccessor(gltf, binary, jnt);
    final weights = readGltfAccessor(gltf, binary, wgt);
    if (positions == null || joints == null || weights == null) return null;
    final count = positions.length ~/ 3;
    if (joints.length < count * 4 || weights.length < count * 4) return null;
    final used = <int>{};
    var margin2 = 0.0;
    for (var v = 0; v < count; v++) {
      final x = positions[v * 3], y = positions[v * 3 + 1];
      final z = positions[v * 3 + 2];
      for (var k = 0; k < 4; k++) {
        if (weights[v * 4 + k] <= 0) continue;
        final slot = joints[v * 4 + k].round();
        if (slot < 0 || slot >= bindPositions.length) continue;
        used.add(slot);
        final b = bindPositions[slot];
        final dx = x - b.x, dy = y - b.y, dz = z - b.z;
        margin2 = math.max(margin2, dx * dx + dy * dy + dz * dz);
      }
    }
    if (used.isEmpty) return null;
    return _PrimitiveBounds(
      geometry,
      used.toList()..sort(),
      math.sqrt(margin2),
    );
  }
}
