// import 'package:ar_flutter_plugin/ar_flutter_plugin.dart';
// import 'package:ar_flutter_plugin/datatypes/node_types.dart';
// import 'package:ar_flutter_plugin/models/ar_node.dart';
// import 'package:flutter/material.dart';
// import 'package:vector_math/vector_math_64.dart' as vector;
//
// class SlamScreen extends StatefulWidget {
//   const SlamScreen({super.key});
//
//   @override
//   State<SlamScreen> createState() => _SlamScreenState();
// }
//
// class _SlamScreenState extends State<SlamScreen> {
//   late ARSessionManager arSessionManager;
//   late ARObjectManager arObjectManager;
//
//   // To keep track of nodes and prevent duplicates
//   final Set<String> _pointIds = {};
//
//   @override
//   void dispose() {
//     arSessionManager.dispose();
//     super.dispose();
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: AppBar(title: const Text('SLAM Map Building')),
//       body: ARView(
//         onARViewCreated: onARViewCreated,
//         // Show the feature points that SLAM is detecting
//         showFeaturePoints: true,
//         // Show detected planes (floors, walls)
//         planeDetectionConfig: PlaneDetectionConfig.horizontalAndVertical,
//       ),
//     );
//   }
//
//   void onARViewCreated(
//       ARSessionManager arSessionManager,
//       ARObjectManager arObjectManager,
//       ARAnchorManager arAnchorManager,
//       ARLocationManager arLocationManager,
//       ) {
//     this.arSessionManager = arSessionManager;
//     this.arObjectManager = arObjectManager;
//
//     // Listen for new anchors (feature points) detected by SLAM
//     arAnchorManager.onAnchorsUpdated.listen((updatedAnchors) {
//       for (var anchor in updatedAnchors) {
//         // We only care about the raw feature points for mapping
//         if (anchor.type != AnchorType.point) continue;
//
//         // Avoid adding the same point multiple times
//         if (!_pointIds.contains(anchor.name)) {
//           _pointIds.add(anchor.name);
//
//           // Here, you would save the anchor's 3D position to build your map
//           // For now, we'll just draw a small sphere to visualize it
//           debugPrint("New map point detected at: ${anchor.transform.getTranslation()}");
//
//           var newNode = ARNode(
//             type: NodeType.local,
//             uri: "assets/models/sphere.glb", // Using the .glb asset
//             scale: vector.Vector3(0.01, 0.01, 0.01), // Make it very small
//             transformation: anchor.transform,
//           );
//           this.arObjectManager.addNode(newNode);
//         }
//       }
//     });
//   }
// }