# tinyNeDO v2 for Godot 4.8

Local Godot runtime port, derived from [wrong-nebula/tinyNeDO](https://github.com/wrong-nebula/tinyNeDO/tree/4add69b0a58375a8cace0a77036ca5d99e071dfa). Keep LICENSE and NOTICE. Original sources and weights are distributed under Apache-2.0. This package is an independent implementation of the Godot host.

## Changes

- Replaced the upstream Godot startup stub with solver.gd and a runtime TinyNedoCloth class. Uses the upstream 16-vertex BFS partitioning concept, fine/coarse CSR, rest triangles, hinges, substeps, contact against a floor and one sphere, a moving pin group and world-space mesh readback. The main demo calls the solver directly to measure its cost.
- Retained 13 unmodified Vulkan sources in kernels and the original tiny_nedo_v2_w32.f32.bin. At runtime adapt GLSL half types to float and pad two push constants to 16 bytes. V2 scalar neural updates, constant fraction of 1. No broadphase, self-contact, tearing, V3, volumetric objects or arbitrary skinned collision. No guarantee of bit parity with native FP16.
- Drop addons/tinynedo under res://addons. Godot registers the class on project import. No autoload or EditorPlugin needed. Use Forward+ with Vulkan and subgroup operations. For an exported build include *.comp, *.bin, LICENSE, NOTICE and PORT.md as non-resource files and test on target. Editor playback was tested. Export templates and packaged games were not tested.
- Use one indexed, non-skinned triangle surface. No morphs. Use a dedicated mesh, without tangent-space normal maps. Assign target_mesh_instance, pin_indices (or a red vertex mask), optionally pin_driver and sphere_driver with sphere_radius in metres. One pin driver may be a BoneAttachment3D. Keep all references live, scales nonzero, physics at 60 Hz. The node restores the original mesh on stop. Keep many characters on cheaper LODs because GPU synchronization and mesh streaming have CPU cost.
