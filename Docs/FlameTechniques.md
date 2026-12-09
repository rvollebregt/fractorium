# Fractal flame techniques

Short recipes for good-looking flames in Fractorium. The techniques come from Apophysis tutorials and carry over directly: Fractorium reads the same flame format and includes the Apophysis plugin variations (waves2, unpolar, juliascope, bubble, cylinder, crackle, cross and others) without separate plugin files.

## Core principles

- **Base plus structure.** Most strong flames combine a low-weight *base* transform (blur, gaussian_blur, spherical, hemisphere) with a high-weight *structure* transform (julian, waves2, linear with a small spherical). Weight ratios of 1:10 to 1:30 are common.
- **Start blank.** Begin from an empty flame with one linear transform. A random flame hides which transform does what.
- **Weights decide density.** A transform's weight sets how often it is chosen, so how much of the image it draws. High-weight transforms form the structure; low-weight ones add detail, glow or texture.
- **Color follows structure.** Each transform pulls the point's color toward its *color index* by its *color speed*. Distinct color indexes per transform separate the parts of the image; low color speeds give smooth gradients and high speeds give sharp color bands. Negative color speeds push colors away and give stronger contrast.
- **The final transform shapes everything.** Every point passes through it before plotting and it does not feed back into the iteration. One variation there (julian, swirl, polar, elliptic, foci) can turn the whole flame into flowers, spirals or tunnels without breaking the structure underneath.
- **Pre and post affines differ.** The pre-affine moves points *before* the variations and changes the shape; the post-affine moves the *result* and repositions a shape without changing its outline.
- **Rotate the palette.** Rotating the gradient moves its start away from dark colors and often lifts a dull flame more than any transform edit.

## Recipes

### Mirrored pair (first flame)
- Two linear transforms, scaled down, one moved 1 left and rotated 90° counter-clockwise, its duplicate moved 1 right and rotated 90° clockwise.
- Transform 2 weight 1, transform 1 weight 0.5; color index 1.0 on one of them.
- Brightness 10, gamma 3.5.
- *Why it works:* opposite rotations create a balanced, spiralling structure from only two maps.

### Basic flower
- Transform 1: spherical 1, moved up 0.5 and right 0.2, rotated 105° clockwise, weight 0.75, color speed about 0.66, flipped horizontally for symmetry.
- Transform 2: linear 0.55 plus radial_blur 0.45 (radial_blur_angle 0.24), heavily scaled down, moved right 0.6, rotated 105°, weight 0.23, color index 1.0, color speed about 0.015.
- Gamma 1.2, brightness 1.2–3.
- *Why it works:* the spherical inversion forms the bloom and the radial blur draws the petals.

### Advanced flower with julian final
- Base: gaussian_blur 0.25–0.6, weight 0.3–0.8, color index 0.85, color speed 0.4–0.9.
- Structure: linear 0.75–1.4 plus spherical 0.05–0.3, weight 10–30, color index 0.25, color speed 0.9.
- Final transform: julian 1, power −2, dist 1.
- Gamma 3.
- *Why it works:* the julian final with negative power folds the blurred structure into petals around the centre.

### Grand julian
- Base: blur 0.25, weight 2.
- Structure: julian 1 (power 2, dist −1), weight 15, rotated 45°, moved up 0.3, color index 0.94.
- Detail layers: julian 0.46 with power 22, and a duplicate with julian 0.56 and power 12 (dist −1, color speed −0.5). Add a layer with power 26 and a little gaussian_blur.
- *Why it works:* stacked julians with different powers create rings of detail at several scales.

### 3D julian
- Base: hemisphere 0.35 plus pre_blur 0.5.
- Structure: julian 0.85 (power 2, dist −1) plus hemisphere 0.0125, weight 10.
- Detail: julian with powers 6–25, plus zcone, ztranslate and zscale for depth.
- Camera pitch around 40°, perspective 0.2–0.75, a little depth blur.
- *Why it works:* the z-variations separate the julian rings in depth and the tilted camera shows them as stacked layers.

### Gnarls
- Base: linear 1 plus radial_blur 1 (angle 1), weight 0.125.
- Structure: waves2 1 (freqx 2, freqy 2, scalex 0.05, scaley 0.2), weight 10, rotated 90°, moved 2 right and 2 down; adjust the triangle in steps of 0.001–0.01.
- Texture: horseshoe 0.28, hyperbolic 0.52, unpolar 0.46.
- Color speed 0.9–0.975 on the structure.
- *Why it works:* waves2 at high weight draws flowing, tangled lines; tiny triangle changes give large shape changes.

### Tiles
- Four linear transforms of weight 10, color speed 1, offset to (−1, 1), (1, 1), (1, −1) and (−1, −1): together they form a square grid.
- Shapes inside the tile: bubble, cylinder and juliascope (power 2) with opacity 0, placed with post-affine moves, scales and 45° rotations.
- Final transform: foci 0.5 plus spherical 0.1.
- Gamma 3.5, filter radius around 0.45 for crisp edges.
- *Why it works:* translations tile the plane, and post-affine placement keeps each shape's outline intact.

### Final transform exploration
- Four square-shaped transforms (square, or blur_square) offset by ±1 in a grid, each with its own color index.
- Final transform: try single variations at weight 1 (swirl, polar, lazysusan, elliptic, foci), then mixes of two.
- Gamma 5, brightness 20.
- *Why it works:* a simple base makes the final transform's effect easy to read; swirl mostly changes lighting, polar and elliptic change the shape.

### Feather spiral vortex
- **Feather:** a spine map that contracts slightly toward the tip (scale 0.9–0.96, small rotation, step along x), plus two barb maps that are long and thin (about 0.6 along the barb, 0.06–0.12 across it) at ±30–70°. Two spine maps with different contractions give irregular barb spacing; adding waves, swirl or curl to the barbs makes them soft.
- **Spiral:** a final transform that shears (y += k·x), then applies exponential. In this log-polar mapping x becomes log-radius and y the angle, so a straight feather becomes a logarithmic spiral arm.
- **Arms:** post_julian with power n and dist n in the same final transform creates n evenly spaced arms without changing the radius.
- **Vortex depth:** a map z ↦ 0.95·z + (−d, e) shrinks and rotates around the centre in log-polar space and adds smaller feathers spiralling inward. A second map with a much larger shift fills the centre.
- **Color:** give the spine a color speed close to 1 − its contraction. Color then changes linearly with log-radius, such as fire at the base and blue at the tips.
- **Organic look:** different barb lengths and angles per side, a gentle post_waves2 warp in the final transform, and higher gamma (3–4) for dark gaps.

### Flowing fire flames
- Four transforms, with color indexes 0, 0.33, 0.67 and 1 and color speeds of 0.5–0.8:
  1. curl 1 (c1 −0.33, c2 −0.10);
  2. eyefish 0.56 + linear 0.44;
  3. spherical 0.34 + linear 0.66;
  4. swirl 1 at a low weight (0.2–0.35), because a high weight draws wide outer rings.
- Detail: heart 0.5 + linear 0.5, and ex 0.5 + linear 0.5, each at weight 0.35 and scaled to 0.3–0.5.
- Final transform: linear 1 with a stretched pre-affine (1.5 wide, 0.85 high, slight shear) for a horizontal sweep.
- Palette: navy and steel blue at the low end, ember red, orange and golden yellow at the high end. Highlight power −1 keeps the fire saturated.
- *Why it works:* curl and swirl bend the orbits into flowing strands, eyefish and spherical fold them into tongues, and heart and ex add flickering wisps without blurring.

### Pointed blade vortex (wedge + curl)
- Spiral: wedge 1 (angle 1, count 1, hole 0) at weight 1.5 with a rotation of about 70° and a large offset (3.4, 1.2). Every application turns and shrinks toward the centre, so blades repeat smaller and smaller into a vortex.
- Blade: wedge 1 (angle 5.28) with pre_curl 1 (c1 −0.3) and a post-affine flip of 180°: curl bends each wedge into a pointed, curved blade.
- Helpers at opacity 0: linear3D with radial_blur 0.1, and a radial_blur −1 transform with a 45° post rotation, both shaping the flow without drawing.
- Crop: two transforms with post_crop limit the plane to half-planes, which gives the blades clean edges.
- Xaos links them: the spiral mostly follows the blade (chaos 10) and the blade mostly follows the spiral (chaos 10), so blades and spiral alternate.
- A little radial_blur (0.03) on the blade softens the edges.
- *Why it works:* wedge cuts the plane into a pointed sector, curl bends that sector into a blade, and the repeated spiral map arranges the blades into a swirling vortex.

### Feathering hard shapes with barb transforms
- Add a pair of linear transforms that place a small copy of the whole flame: scale 0.2, rotated +55° and −55°, offsets (±0.2, 0.1), weight 0.08 each, cold color index (0.12) with color speed 0.2 (symmetry 0.6).
- Every edge then grows spiky, feather-like barbs, sparks appear in the gaps, and each barb holds a tiny copy of the structure.
- Weight controls how much the barbs take over: 0.08 keeps the original structure with feathery edges; 0.25 and up turns it into a starburst.
- Size controls barb length: 0.2 gives fine barbs, 0.3 longer plumes.
- blur, pre_blur, a wider density filter, julian spikes or waves on the shape itself do not feather it; they only soften or barely change the edges.

### Changing the surface of large shapes
- A shape's surface comes from what feeds it. Follow the xaos chain backwards: the transform that draws the shape usually receives most of its points from one or two helpers, often hidden (opacity 0).
- A helper with radial_blur −1 fills the plane smoothly, and the shape transform folds that fill into a smooth, glossy surface.
- Replacing that radial_blur with cross 0.45 + rays 0.2 turns the surface into smoky, wispy plumes; cross alone at 0.65–0.9 gives sharper, glassier wisps; rays alone affects only part of the shape.
- Transforms added after the shape (barbs, near-identity copies, duplicates of the shape, xaos routing into the shape) do not change the surface of the largest shapes; they move or copy them instead.

## Changing the number of spiral arms

In a vortex built from a repeated spiral map, the rotation per step of that map sets how many arms appear: 90° gives four arms and a round vortex, 140° gives a two-armed S-shaped swirl with long sweeping arms, 180–190° collapses into a flat diagonal, and 200° gives an upright S of feather fans. Keep the spiral's fixed point (the core) in place when changing the rotation: for a new rotation matrix R, set the offset to (I − R)·p, where p is the old fixed point (I − R_old)⁻¹·t_old, and center the camera on p. Changing the arm count changes the composition far more than any final-transform warp.

## Reshaping the composition with a final transform

A final transform changes the composition without touching the structure, because it does not feed back into the iteration.
- Pivot on the point of interest: set the final's pre-affine to a pure translation by −core, and its post-affine to the reshaping matrix with an offset of +core. Variations in the final (swirl, waves2) then act around the core.
- A horizontal stretch (about 1.6 wide, 0.65 high) turns a round vortex into a sweeping, S-shaped horizontal plume. Adding a shear of about 0.3 makes the sweep lean, and leaves dark gaps above and below.
- Strong stretches (2.2 by 0.5) flatten everything into a band; a mild stretch (1.4 by 0.75) keeps more of the vortex.
- Give the final transform an explicit color_speed of 0. The legacy symmetry attribute is not read as color speed, so the final keeps the default 0.5 and blends every point toward its own color.

## Coloring by depth

In a vortex or spiral, the transform that pulls points toward the centre is applied most often to points near the centre. Give that transform the hottest palette color with a moderate color speed (symmetry about 0.8, color speed about 0.1), and give the other visible transforms a cold color index (about 0.1). Color then follows depth: white-yellow in the core, orange in the middle, steel blue on the outer blades. A palette running from steel blue at index 0 through ember red to yellow-white at index 1 gives a fire core with cold outer blades.

## Working from examples

Starting from a strong existing flame and changing its coloring and framing gets closer to a target image than building from scratch. The workflow:
1. Collect a large set of flames (the bundled examples, or parameter packs).
2. Render every flame as a thumbnail and rank the thumbnails against the target: edge directions, brightness layout, coverage, fine texture and hue.
3. Review the top results by eye; automatic ranking leans on color, so structure needs a human look.
4. Keep the structure of the best match; change the palette, color indexes and color speeds first, then framing, then small texture additions.

## Variation combinations

Results of a structured search: families of 9 flames each, built from one set of variations with random affines, all with the same fire palette and automatic framing, then compared side by side. Changing affines within a working combination keeps its character; changing the variation set changes the look completely, so pick the combination first and tune afterwards.

### Combinations that work together
| Combination | Look | Reliability |
|---|---|---|
| curl + eyefish/linear + spherical/linear + swirl | flowing flame strands and tongues | very high: nearly every random affine gives a fire-like result |
| swirl + swirl + linear/bubble/polar + swirl/sinusoidal/polar | feathery plumes and curling crescents | medium |
| swirl + bubble/polar + sinusoidal | rising flames, smoke columns | medium |
| linear + swirl + spherical (+ horseshoe) | classic curved flame crescents | medium |
| foci + bubble + eyefish | arcs, loops and spirals | medium |
| rings2 / fan2 + julian | flame wisps and fans | low |

### Detail variations on a flowing-flame base
One extra transform at weight 0.35, scaled to 0.3–0.5, added to the curl/swirl base above:

| Variation | Effect |
|---|---|
| heart (0.5 with linear 0.5) | adds flame tongues and wisps |
| ex (0.5 with linear 0.5) | adds fine flickering strands |
| horseshoe | adds flowing volume |
| julian, power 5 | adds small curls |
| julian, power −3 | adds outer rings |
| spherical | washes the image into haze |
| foci | washes the image into haze |
| hyperbolic (0.6 with linear 0.4) | adds a horn-shaped streak |

Two good detail transforms together (heart and ex) add more texture than either alone and stay crisp.

### Combinations that rarely give flame-like results
- **julian stacks on a blur base:** grainy clusters and rosettes; good for julian flowers and rings, not for flowing flames.
- **julian or juliascope finals on a spherical base:** rings and holes.
- **waves2 on a radial-blur base:** tentacles and gnarls.
- **bipolar + elliptic + polar:** mostly empty frames with small fragments, and occasional cloudy fills.
- **spherical or foci as an extra detail transform:** haze over the whole image.

### Search method
- Generate many flames per variation family, not one, and compare them side by side; most random affines fail, and a family is only good if several of its candidates are.
- Frame every candidate automatically from its own point cloud, so off-centre or tiny results are not mistaken for bad ones.
- Keep the palette fixed during the search, so structure is compared, not color.
- Once a combination works, explore its neighbourhood by perturbing the affines slightly, then add one detail transform at a time.

## Coloring and rendering

- **Gamma** brings out faint structure; 2–4 suits most flames, up to 5 for sparse ones.
- **Brightness** 4–20 depending on density; raise it with gamma.
- **Highlight power** pushes the densest areas toward white for a hot core; lower or negative values keep colors saturated.
- **Density estimation** blurs sparse areas and keeps dense areas sharp. A larger radius smooths grainy outer areas but softens fine strands; 2–4 keeps detail.
- **Filter radius** 0.5 for crisp edges, 1 for smooth ones.
- **Quality** 1000 for previews of the final look, 3000 or more for finished images; supersample 2, at most 3.
- **Opacity 0** on a transform lets it shape the flame without drawing its own points.

## Finding out what a variation does

- Test it as a post variation on a plain square or sineblur, and as a final transform on a simple test pattern.
- Tiled squares test pattern: square 0.5 plus four linear transforms offset by (±0.5, ±0.5).
- Tiled lines test pattern: cylinder 0.1 with pre_blur, plus two linear transforms offset by (±0.4, 0).
- Change every parameter, then move, scale and rotate the pre-affine.
- Fractorium's File › Create Reference File renders this kind of overview for all variations.

## Variation notes

- **julian:** power sets the number of copies (integer; negative inverts), dist reshapes the hole (negative is spherical-like). power −2 or 2 with dist ±1 is the classic flower and ring maker.
- **julian2:** julian with its own affine inside the variation.
- **juliascope:** julian with mirrored copies, for kaleidoscope symmetry.
- **spherical:** inversion (x, y)/(x² + y²); small amounts (0.05–0.3) mixed with linear add curvature without collapsing the shape.
- **exponential:** maps horizontal lines to rays and vertical lines to circles; the basis of log-polar spirals.
- **waves2:** sine displacement per axis; low frequency and small scale give organic warps, higher values give gnarls.
- **loonie and lazysusan:** both act on a unit circle around the origin, so parameters can often be swapped between them.

## Sources

- [Tuts+: An Introduction to Apophysis](https://design.tutsplus.com/articles/fractal-art-an-introduction-to-apophysis--cms-22248)
- [Tuts+: Basic Fractal Flowers](https://design.tutsplus.com/tutorials/fractal-art-how-to-create-basic-fractal-flowers-in-apophysis--cms-22591)
- [Tuts+: Advanced Flowers](https://design.tutsplus.com/tutorials/fractal-art-advanced-flowers-in-apophysis--cms-22686)
- [Tuts+: Grand Julians](https://design.tutsplus.com/tutorials/fractal-art-how-to-create-grand-julians-in-apophysis--cms-23425)
- [Tuts+: 3D Julian Fractal](https://design.tutsplus.com/tutorials/fractal-art-create-a-3d-julian-fractal-in-apophysis--cms-23669)
- [Tuts+: Using Final Transforms](https://design.tutsplus.com/tutorials/fractal-art-using-final-transforms-in-apophysis--cms-23189)
- [Tuts+: Creating Gnarls](https://design.tutsplus.com/tutorials/fractal-art-creating-gnarls-in-apophysis--cms-22933)
- [Tuts+: Tile Fractal](https://design.tutsplus.com/tutorials/fractal-art-create-a-tile-fractal-in-apophysis--cms-22388)
- [tatasz: How to find out what a transform does](https://www.deviantart.com/tatasz/journal/How-to-find-out-what-a-transform-does-486206135)
- [Julia variation reference](https://github.com/sidwellr/Variations/blob/master/julia/julia.md)
- [Wikipedia: Fractal flame](https://en.wikipedia.org/wiki/Fractal_flame)
- [FRACTALLOOT: JWildfire flame parameters](https://github.com/chronologicaldot/FRACTALLOOT) (pointed blade vortex: "Furious Shark Teeth")
