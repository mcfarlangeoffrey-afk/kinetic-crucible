# Third-Party Asset Credits & Commercial License Provenance

Kinetic Crucible ships exclusively with commercially cleared assets (CC0 Public Domain, CC-BY 4.0 with attribution, MIT, or custom authored works).

## Motion Capture & Character Animation

### 100STYLE Human Locomotion Dataset (CC-BY 4.0)
- **Authors:** Ian Mason, Sebastian Starke, and Taku Komura (University of Edinburgh)
- **Publication:** *"Real-Time Style Modelling of Human Locomotion via Feature-Wise Transformations and Local Motion Phases"*, Proceedings of the ACM on Computer Graphics and Interactive Techniques (PACMCGIT), Vol. 5, Issue 1, 2022.
- **Official Archive:** Zenodo Record `8127870` (`https://zenodo.org/records/8127870`) / `https://www.ianxmason.com/100style/`
- **License:** Creative Commons Attribution 4.0 International (**CC-BY 4.0** — commercial distribution permitted with attribution).
- **Usage in Kinetic Crucible:** Curated locomotion styles retargeted onto Kinetic Crucible's shared humanoid rig and baked into `data/motion_db/humanoid_loco.mdb` for real-time Motion Matching.

### Quaternius Universal Animation Library (UAL1) (CC0 1.0)
- **Author:** Quaternius (`https://quaternius.com/`)
- **License:** **CC0 1.0 Universal** (Public Domain).
- **Usage in Kinetic Crucible:** Baseline retargeted adult humanoid animations in `models/animations/humanoid_aaa_anims.glb`.

### KayKit Dungeon / Adventurer Skeleton & Prop Foundations (CC0 1.0)
- **Author:** Kay Lousberg (`https://kaylousberg.com/`)
- **License:** **CC0 1.0 Universal** (Public Domain).
- **Usage in Kinetic Crucible:** Shared 41-joint humanoid skeleton topology and dungeon prop foundations.

## Photogrammetry Materials, Props & HDRI Lighting

### Poly Haven Photogrammetry PBR Textures, 3D Props & HDRIs (CC0 1.0)
- **Source:** Poly Haven (`https://polyhaven.com/`)
- **License:** **CC0 1.0 Universal** (Public Domain — commercial distribution permitted without restriction).
- **Usage in Kinetic Crucible:**
  - Dark-cathedral architectural photogrammetry PBR scans (`rock_tile_floor_02`, `large_floor_tiles_02`, `cobblestone_floor_04`, `stone_brick_wall_001`, `dark_rock_02`, `dark_wooden_planks`) color-graded and packed into `art/pbr3d/` and `models/arch/`.
  - Hero material PBR scans (`forged_iron`, `tarnished_brass`, `dark_leather`, `worn_leather`, `wool_coat`, `gambeson_linen`, `crushed_velvet`), `cathedral_hdri_1k.hdr`, and sculpted CC0 dungeon props.

## Engine & Rendering
- **Godot Engine 4.7.2** — MIT License.
