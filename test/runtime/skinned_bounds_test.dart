import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_vrm/flutter_vrm.dart';
import 'package:vector_math/vector_math.dart';

/// A skinned two-joint stick: joint A at the origin, joint B 1 m above it.
/// One vertex sits on A, the other 0.2 m above B.
({Map<String, dynamic> gltf, Uint8List bin}) _stick() {
  final bytes = BytesBuilder();
  void floats(List<double> v) =>
      bytes.add(Float32List.fromList(v).buffer.asUint8List());
  floats([0, 0, 0, 0, 1.2, 0]); // POSITION, offset 0, 24 bytes
  bytes.add(Uint8List.fromList([0, 0, 0, 0, 1, 0, 0, 0])); // JOINTS_0 at 24
  floats([1, 0, 0, 0, 1, 0, 0, 0]); // WEIGHTS_0 at 32, 32 bytes
  // Inverse bind matrices at 64: identity for A, translation (0, -1, 0)
  // for B (column-major).
  floats([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
  floats([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, -1, 0, 1]);
  final bin = bytes.toBytes();
  Map<String, dynamic> accessor(int offset, int count, String type, int ct) => {
    'bufferView': 0,
    'byteOffset': offset,
    'count': count,
    'type': type,
    'componentType': ct,
  };
  final gltf = <String, dynamic>{
    'buffers': [
      {'byteLength': bin.length},
    ],
    'bufferViews': [
      {'buffer': 0, 'byteLength': bin.length},
    ],
    'accessors': [
      accessor(0, 2, 'VEC3', 5126),
      accessor(24, 2, 'VEC4', 5121),
      accessor(32, 2, 'VEC4', 5126),
      accessor(64, 2, 'MAT4', 5126),
    ],
    'meshes': [
      {
        'primitives': [
          {
            'attributes': {'POSITION': 0, 'JOINTS_0': 1, 'WEIGHTS_0': 2},
          },
        ],
      },
    ],
    'skins': [
      {
        'joints': [1, 2],
        'inverseBindMatrices': 3,
      },
    ],
    'nodes': [
      {'name': 'body', 'mesh': 0, 'skin': 0},
      {
        'name': 'a',
        'children': [2],
      },
      {
        'name': 'b',
        'translation': [0, 1, 0],
      },
    ],
  };
  return (gltf: gltf, bin: bin);
}

void main() {
  test('skinned bounds follow the joints, grown by the vertex margin', () {
    final (:gltf, :bin) = _stick();
    final geometry = UnskinnedGeometry();
    final body = Node(
      name: 'body',
      mesh: Mesh.primitives(
        primitives: [MeshPrimitive(geometry, UnlitMaterial())],
      ),
    );
    final b = Node(
      name: 'b',
      localTransform: Matrix4.translation(Vector3(0, 1, 0)),
    );
    final a = Node(name: 'a')..add(b);
    Node(name: 'root')
      ..add(body)
      ..add(a);

    final bounds = VrmSkinnedBounds(gltf, bin, [body, a, b]);
    expect(bounds.primitiveCount, 1);

    bounds.update();
    var box = geometry.localBounds!;
    expect(box.min.x, closeTo(-0.2, 1e-6));
    expect(box.min.y, closeTo(-0.2, 1e-6));
    expect(box.max.y, closeTo(1.2, 1e-6));

    // The skeleton travels 5 m (root motion): the box goes with it.
    a.localTransform = Matrix4.translation(Vector3(5, 0, 0));
    bounds.update();
    box = geometry.localBounds!;
    expect(box.min.x, closeTo(4.8, 1e-6));
    expect(box.max.x, closeTo(5.2, 1e-6));

    // Bounds are in the skinned node's space.
    body.localTransform = Matrix4.translation(Vector3(1, 0, 0));
    bounds.update();
    expect(geometry.localBounds!.min.x, closeTo(3.8, 1e-6));
  });

  test('primitives without skinning data keep their bounds', () {
    final (:gltf, :bin) = _stick();
    ((gltf['meshes'] as List).first['primitives'] as List).first['attributes'] =
        {'POSITION': 0};
    final geometry = UnskinnedGeometry();
    final body = Node(
      name: 'body',
      mesh: Mesh.primitives(
        primitives: [MeshPrimitive(geometry, UnlitMaterial())],
      ),
    );
    final bounds = VrmSkinnedBounds(gltf, bin, [body, Node(), Node()]);
    expect(bounds.primitiveCount, 0);
    bounds.update();
    expect(geometry.localBounds, isNull);
  });
}
