# Changelog

## 0.4.5

- 分开设置水体、云雾和材质，增加 13 项中英文调节选项，保留原有画质预设。
- 水下仰视改用宽角度透射过渡，减弱倒影，修正手持物附近的天空错位和重复太阳。
- 将落叶、苍白苔藓地毯等薄植被排除在整格体素遮挡之外，保留贴图轮廓投影。
- 连续插值投影滤波，分离提灯直射与环境遮蔽，手持模型不再参与墙面接触遮蔽。
- 限制高度贴图跨色边的视差偏移，保护纹理边界，恢复放大时的地表细节。
- 缩短云层内部水平视线的采样间距，让高空视角的云层在可见地形和水面前正确截断。

## 0.4.4

- 补齐大气散射的 Eric Bruneton 与 INRIA 两份 BSD 声明，记录 Krzysztof Narkowicz 色调映射曲线的 CC0 来源。保持原有色调、夜雾和主许可。
- 独立重写出水镜头的水滴布点，保留水膜、流动和折射逻辑。附上旧版相关算法的 David Hoskins MIT 声明以备查阅。
- 发布附件 THIRD_PARTY_NOTICES.txt 包含出处和补充声明，适用范围见文件中的版本说明。历史标签与 ZIP 保持原样。

## 0.4.3

- 减轻主世界晴夜的地形、水面和天际线雾气，保留远处的空气透视。白天与大雨时的雾效不变。
- 在「材质与天空」新增「夜雾浓度」。默认值为 0.35，设为 0 可关闭晴夜雾，设为 1 可恢复 0.4.2 的浓度。

## 0.4.2

- 调整低视角水波的反射方向与折射光程，减少远岸倒影断裂和水草透亮。沿岸优先保留最近的有效交点，在缺失处按投影深度补足远景。
- 水面与地形共享夜雾的消光和散射颜色，夜空沿地平线向同一雾色过渡。调整白天空气散射和高光保色。
- 金属按材质颜色与粗糙度分配反射光，提高有天空照明时的暗部层次，限制封闭空间中的额外补光。
- 成对读取反射深度，跳过完全被遮挡的水面、零密度云层和无贡献的材质计算。保留默认采样步数、反射距离、阴影分辨率、间接光和景深。

## 0.4.1

- 入水后独立测光，出水时限制曝光增益。越过水面时丢弃上一个介质的时域颜色与对焦历史。
- 低角度倒影利用岸线深度补足追踪空隙，降低天空亮带。按太阳方向与沿途遮挡估计林间散射，调整远景与下界雾色。
- 三个维度统一读取近景地形的法线、微遮蔽、高度与反射贴图。区分金属、非金属和雨水薄膜，修正干地反光。
- 改进下界发光方块的亮度分布和金属倒影。使用屏幕内可见纹理，屏幕外按体素表面估算。修复实体方块墙角的接触漏光。

## 0.4.0

- 景深默认开启。准星附近多点测距，平滑切换焦平面。可单独调节光圈、对焦速度和固定距离。
- 室内测光考虑近处遮蔽物和天光，窗外保留明亮的逆光。走到室外后，曝光随时间回落。区分明适应与暗适应。
- 分离玻璃的有色透射和表面反射，降低正视时的追踪成本。多层玻璃仍使用近似透射。
- 收窄室内灯的补光范围，调整下界暖灯的发光颜色、点光与反照。末地降低星尘亮度，调整环带、逆光散射与岛面明暗。
- 均衡预设默认关闭普通方块实体投影，画质预设保留。动态实体的投影路径跳过静态体素写入。
- 重组中英文 Iris 设置，按功能和开销为选项配色。

## 0.3.6

- 统一主画面、体素缓存、反射和屏幕探针的环境光。主世界昼夜交替时，主光先衰减再换向，阴影与间接光使用同一月光方向。
- 顶点遮蔽和接触遮蔽取较强的一项，减少墙角重复压暗。日照阴影不再整体扣除点光源，收窄灯光的远端补光。
- 缓存命中只使用已计算的投影阴影，避免窗内的直射光重复衰减。玻璃表面的漫反射使用同一套环境光和灯光。
- 下界按表面朝向区分熔岩反照和上方漫射。末地统一星体方向光与阴影范围外的衰减，保留阴影中的冷色层次。修复两个维度的夜视补光。

## 0.3.5

- 出水时镜头短暂挂水。水膜破开后留下滑动的水痕、汇流的水珠和局部失焦，重新潜水立即清除。可在镜头设置中调整或关闭。
- 主世界天空按视线光程和太阳方向计算散射。积云沿光照方向估算遮挡，细化云缘，改善高空视角和水面倒影。
- 区分叶片正面受光和背光透射，补足探针没有采到的天空反射光。草方块侧面参与接触遮蔽，顶面沿用原有光照。

## 0.3.4

- 分开计算入水光线穿过的水深和视线到水底的距离。浅滩保留沙石与水草颜色，深水逐渐过渡到低亮度的蓝绿色。
- 按水面的投影面积过滤不同尺度的风浪。细波单独扰动云影和太阳高光，水底轮廓随长波轻微偏移，贴水远景保留部分倒影。
- 动态实体仍然参与阴影绘制，但不再占满整个体素，避免水面在游动的生物周围反射出方块。
- 相机离开水面后，镜头上的水珠会沿不同路径滑落，拖出短水痕并逐渐消散。重新潜水会立即清除。在「镜头」中可以调节「出水水滴」强度，或设为 0 关闭。
- 减弱贴水时的掠角镜面反射，扩大水线附近的过渡范围，保留水底细节及从岸上观察的远处倒影。水滴只在最终显示时叠加，不写入曝光或场景历史。

## 0.3.3

- 增加林下散射光，减轻间接光的重复遮蔽。对低角度阳光和直射高光作柔和压缩，在阴影边缘补充过滤。
- 主世界近处的树叶会随风摆动，投影同步变化。在「材质与天空」中可分别调节树叶摇摆和地表纹理过滤，设为 0 可关闭。
- 火焰与点燃的熔炉分开着色。普通火焰与灵魂火保留自身颜色和局部照明，火焰平面不再投下实心阴影。
- 镜头穿过水面时分别过渡到空气侧和水下视野，修复近裁剪面切断倒影、贴水时上下画面像镜像的问题。
- 水下反射计入两段光程，透过水面看向天空时按临界角过渡，减少水雾在历史帧中反复叠加。
- 水下日照随估计水深衰减，水上、水下共用动态焦散。海带与海草作为薄片植物处理，避免反射中出现绿色实心方块。
- 近岸屏幕外反射利用局部体素和表面光照缓存补充。离屏部分采用方块平均颜色，细节仍可能与屏内倒影不同。

## 0.3.2

- 修复走路时相机偏移导致的整片阴影闪动。原生地形、屏幕探针、历史帧和 Voxy 远景统一按相机投影中心计算。
- 水面改用随风移动的多尺度波纹和水底焦散。反射与折射区分水面、水底及远景深度，减少岸边错位与重复亮条。
- 调整树叶细节过滤、远景高对比纹理、晴天云层和背光坡面。减轻玻璃叠色与下界室内的红色偏光，保留原有草地配色。
- 静止时交替刷新通过深度及法线检查的探针。关闭时域降噪可逐帧计算。快速运动或遮挡变化仍会增加计算量。
- 用远景深度近似 Voxy 表面的局部日照遮挡。近处探针与远处天空补光按覆盖范围过渡，避免重复补光。
- 新增「方块实体投影」选项。流畅预设在阴影阶段跳过普通方块实体，均衡和画质预设保持开启。

## 0.3.1

- 新增共享的体素表面光照缓存和前后帧辐亮度反馈。屏幕探针重建局部间接光，减轻墙面上成片的斜纹和不连续的明暗。
- 增加带遮挡的局部点光。独立控制光源光晕、接触阴影和点光强度。修正屋檐下背光面过亮和雨天窗景层次。
- 玻璃结合屏幕与体素反射。水面反射处理 Voxy 远景深度，减少岸线误命中。末地阴影跟随黑洞方向。
- 新的光照计算有额外 GPU 开销。静态方块、有限距离与简化几何仍会限制反射及间接光精度。

## 0.3.0

- 独立实现 Iris 光影管线，发行附件可直接放入 shaderpacks，无需其他光影包。旧预设请重新选择。
- 分离直射、漫射天光与灯光，修正雨天白墙过亮、窗外过暗。保留窗景雨雾和灯笼近场暖光。
- 区分木箱与金属扣。按表面方向与局部遮挡计算反射，增加金属亮度和雨天补光设置。
- 半分辨率体素漫反射、时域去噪和有限距离屏幕外反射。支持 Voxy 远景、三维度天空与水面折射。
- 本版采用一次漫反射反弹。楼梯采用整格近似，未覆盖 0.2 系列的全部高级材质功能。
- 许可采用 GPL-3.0-only，保留早期 LumenTrace 自有模块的 MIT 声明。

## 0.2.17-alpha

- Shape wave highlights and transmittance across shallow and deep water.
- Improve bounced daylight and material separation under shelter.
- Add a contrast-aware lens response, stop-based adaptation and lighter fair-weather cloud bases.
- Publish standalone LumenTrace additions with a reproducible builder for pinned Photon sources.

## 0.2.16-alpha — 2026-12-20

- Separate flat-interface refraction from slope-driven ripple offsets. Retain submerged steps, limit focused caustics and cross the wave trains on still water.
- Represent solid 1/16-block carpet tops using partial-cell shape 36 in the Overworld. Use the surface colour at diffuse hits and preserve air above the covering.
- Account for nearby coloured floors in the first daylight bounce. Keep the gain out of the recursive term.
- Shade the front and top of wooden furniture separately and isolate rough metal reflection filtering.
- Enable two-step cirrus lighting and increase diffuse sky illumination on dense cumulus in fair weather.

## 0.2.15-alpha — 2026-12-20

- Resolve narrow daylight openings with a bounded shadow filter and visibility-conditioned glass colour. Keep the window response separate from the camera exposure.
- Reduce broad lamp and sky fill on shaded decks while keeping the local light source. Include indoor beam contrast in the radiance returned by voxel hits.
- Reuse stable full-rate Overworld GI samples on alternate frames with variance, motion and disocclusion checks. Leave existing phased modes unchanged.
- Bend still-water wave packets using a continuous shear field with analytic derivatives shared by parallax, normals and water caustics. Give dense fair-weather cumulus more diffuse sky illumination.

## 0.2.14-alpha — 2026-12-20

- Grade daylight terrain and sky seen from shelter separately from indoor materials. Reduce excess fill on terrain without changing sky exposure or metering.
- Fix the fog transmission input for bloom when both volumetric lighting paths are disabled.
- Add Outdoor color through windows to Color grading. Zero restores the previous look.

## 0.2.13-alpha — 2026-12-20

- Restore the low-angle gradient in clear daylight before cloud compositing. The sky lighting map and the global grade are unchanged.
- Expose Clear sky depth on the sky page. Zero restores the previous atmosphere.

## 0.2.12-alpha — 2026-12-20

- Resolve rough dielectric reflections on nearby opaque surfaces separately from their base texture. Reuse the second G-buffer target after opaque shading.
- Reduce alternating subpixel patterns on distant slopes with a depth-weighted filter in native TAA. Correct the orientation of FXAA edge estimates.
- Limit the daylight lift for outdoor surfaces and skies seen through windows based on metered radiance. Reduce the extra glow around bright openings.

## 0.2.11-alpha — 2026-12-20

- Balance lamp spill and cached versus traced indirect light with local sky access. Keep the established foliage and grass response. Add a daylight lamp control.
- Meter sheltered daylight with two ranges of a luminance histogram. Preserve detail in window highlights and the deep tones of interior wood.
- Couple water reflection and transmission per facet, filter distant reflections and align the wave field and the caustic pass.

## 0.2.10-alpha — 2026-12-15

- Water waves now use both horizontal axes and several crossing wave groups. Refracted rays use the camera projection and a bounded estimate of the depth to the bed. The underwater camera retains its own attenuation settings.
- Shallow water no longer doubles its mirror response. The vanilla pixel highlight overlay is opt-in. Water clarity controls absorption on the paths from the sky to the bed and back.
- Reduced transmitted light on distant Voxy canopies and protected pale foliage in daylight. Added localized daylight adaptation for views through windows and a warm midtone control for the Overworld.
- Fixed double tone mapping of the center sample in native TAA and vertical jitter scaling. Static views accumulate longer, with less sharpening of fine noise.


## 0.2.9-alpha — 2026-12-14

- Relief: a block texture without a normal map gets its relief from its own texels. The brightness of a texel is taken for its height (bump mapping from a height field): a texel is level across its middle and slopes to its neighbours, so stone, bricks, planks, netherrack and end stone show the edges of their pixels under every light. Light without a direction of its own (block light, traced light) is taken to come from the brighter side of the light volume. The relief fades out before its slopes get thinner than two pixels. Polished faces of ice, metal, gems and quartz stay level except for their joints, and a resource pack's own normal maps are kept.
- Nether: lava has hotter, yellower currents and cooler, redder ones, and plates of dark crust where it has cooled most; on average it is as bright as before. Lights brighter than white count for more in the bloom, which tells a fire from a dim lamp. The haze settles over the lava sea and thins out above it, the sea lights it from below, and translucent surfaces lie in the same haze. The ambient light has a direction: less from the dark roof, more from below, and the glow of the lava sea on whatever has open air under it. A floor in the open receives a tenth more of it than before (traced 1.5 to 2.0, of which such a floor gets 0.83; flat 0.5 to 0.6), in place of the haze that rough bricks seen along their length no longer mirror (see Reflections). Terrain beyond the reach of the GI rays shapes its ambient light by the ambient occlusion.
- End sky: stars are points a little under a pixel wide, many faint ones for each bright one, coloured by temperature, and a faint galaxy band crosses the sky 40 degrees from the black hole. The accretion disk is drawn as nested annuli that turn at Kepler speeds, each with its own brightness and brighter arcs. Where a ray crosses the gas sheet is found on the curved path, so neighbouring pixels agree on the radius they see. The planet is a gas giant with belts and zones, streaks along the flow, an oval storm, polar haze and limb darkening; its ring has ringlets at six scales and a few nearly empty gaps, and lights the low latitudes of the night side.
- End island: the accretion disk casts shadows as the wide, low source it is. Penumbrae are ellipses that soften sideways three times as fast as along the light, up to 3 blocks, filtered on the receiver's own plane. The filter takes its taps in mirrored pairs and decides from six of them, spread to the rim, whether the rest are needed, so a penumbra that is mostly lit is neither cut short nor grainy; the blocker search takes 12 taps, so that a receiver in the outer penumbra finds its blocker in every frame. The colour filter of the shadows takes its four taps on the receiver's plane as well, and a tap that an opaque caster covers carries no colour rather than black. Counted as black, such a tap shades the receiver a second time: in a build before this release it moved the edge of every penumbra of the pillars into the light by half the penumbra, took back the light that the filter gives inside the shadow and left the ground facing the disk a fifth darker than in 0.2.8. Shadows outside the End keep the filter as it was. The planet returns the light of the disk in its own colour to the faces turned towards it. Obsidian is volcanic glass (refractive index 1.5) whose many curved faces spread its sheen.
- Reflections: each facet of a rough surface mirrors by the angle at which it is seen itself, not by the angle of the face. A rough wall seen along its length, such as the parapet of a Nether fortress, no longer wears a grey and grainy veil of reflected haze over its bricks, where its facets mirror 4 to 10 % of what the face angle gave 30 to 54 %; smooth surfaces are unchanged. In the End, the wide lobes of rough end stone see the accretion disk, in the sky and in the blurred levels of the image, as a bright patch that single rays hit now and then: what they find is capped at 4 times the ambient light, and the disk's highlight on the stone stays where it was.
- Reflections: the rays of a rough reflection follow a Sobol' sequence from blue-noise seeds: the rays of 8 frames, counted from a multiple of 8, take evenly spaced turns and tilts of the lobe, one in every equal strip, where those of the R2 sequence came back to nearly the same few for some 50 frames. Each ray reads the level of the reflected image that matches its share of the lobe (filtered importance sampling). The reflection of a lamp in a polished floor is no longer skewed and hatched, and it flickers less with 2 rays than it did with 4: `SSR_RAY_COUNT` now defaults to 2.
- Reflections: where a nearer object hides the reflected thing from the camera, the depth buffer lets a ray through to the wall beyond. Such hits are checked against the distance that the voxel mirror ray of the pixel found, and a refuted hit gives way to the mirror cache: a polished pillar shows the lamp that another pillar hides, where it used to show sparse sparks of it on the image of the wall. A lamp that a voxel mirror ray finds is as bright as its face is drawn: the colour of the middle of its texture at a fixed part of the luminance of its entry in the light table (0.5, lava 1.68), where the entry itself, with the lamp's own light in front of it on top, made a sea lantern in a mirror white at three times its brightness. With the refuted hits alone, the pillars' images of the hidden sea lantern dimmed the whole test room through the exposure and filled its polished floor with grain (6.8 levels against 5.2 in 0.2.8); with both, the floor has 5.1.
- Performance: the colour of shadowed light is looked up only where light arrives (0.145 ms less at 4K in a closed room on an RTX 5090). The cloud history builds its mipmaps only in the overworld (0.05 ms in the Nether and the End). The sky is not reflected where no sky light arrives, and the relief reads the light volume only where there is block light.
- Host tests run the reflection rules on the CPU: how evenly the Sobol' points cover the lobe over any 2^k frames, the cap of wide lobes in the End, which level a ray reads, and which screen-space hits the voxels refute (`shaders/include/lighting/lumentrace/reflection_rules.glsl`); and the paired taps of the End's shadow filter against Photon's (`shaders/include/lighting/lumentrace/shadow_rules.glsl`), all in `tests/test_scene.cpp`.

## 0.2.8-alpha — 2026-12-13

- End: turn the planet and its ring 9 degrees around the island and tip the ring plane 8.5 degrees. The black hole now stands 8 degrees above the ring's dust band and 21 degrees clear of the planet's limb; before, the band crossed it and the planet cut its left disk wing. The black hole itself, the island light and the pillar shadows keep their direction. The layout constants moved to `lumentrace_end_layout.glsl`.
- Water: sunlight under water fades with the water it really crossed. The shadow colour buffer holds the transmittance of one block of water and the caustic gain, and the receiver raises it to its refracted path from the surface. A bank is clear down to the sand, and a deep bed is dark instead of lit like a puddle. Shadows of waterfalls and of water on glass stay light.
- Water: deeper default absorption (R/G/B 0.42/0.17/0.06 to 0.55/0.26/0.16). The reflection gain of 0.2.7 applies where the bed shows through; deep water reflects the physical amount and reads darker.
- Submerged view: the fog is integrated along the sight line, with light that fades with the water above each point of it. The water is lighter toward the surface and darker toward the depths, and the bed shows through at a distance. 0.2.7 had turned this view nearly black, and it lost all light below 15 blocks of water: twelve samples of the shadow map around the camera now tell open deep water from a flooded cave, which the sky light at the eye cannot. Default underwater scattering drops from 0.03 to 0.01 for a deeper blue. While the camera is submerged, the light on the bed uses the underwater coefficients, like the fog in front of it.
- Caustics: the ripple pattern comes from one shadow texel beside the receiver's own, and only the colour of the water passes the wide penumbra filter. Deep beds show the pattern, which that filter used to average away.
- Snell's window is on by default. From under water, the surface past the critical angle is a mirror: it shows the bed where the mirrored sight line finds it on screen, and elsewhere the light of the water below, by the rule of the submerged fog. Before, the option painted that part with a weak reflection that fell back to the sky. The option is still in the water screen.
- Host tests measure the End sky from eight standpoints on the island and check the underwater light path, the 8-bit shadow colour encoding and the submerged fog against closed forms (`tests/test_scene.cpp`). The experiment runner builds a stepped lake and a row of shadow casters as fixtures, has four more submerged camera positions, and can add optional mods to a game directory of its own (`voxy-check`).

## 0.2.7-alpha — 2026-12-13

- Sample lamps, torches, fire and lava explicitly: a light grid summarises the emitters of the voxel volume each frame, and every GI sample picks one group of them in proportion to the light it would send and traces a shadow ray to it. Rooms lit by a few lamps lose their grain, and lamps cast shadows.
- Filter the GI cache with a wide plane-aware kernel in its own half-resolution pass. Read the previous frame's cache at ray hits, so light keeps bouncing.
- Nether: ambient light arrives by GI rays that leave the surroundings, so recesses and fortress corridors are darker than open rock. Add distance fog with biome-dependent haze. Keep the hue of lava, fire and crimson fog instead of clipping them.
- End: a thinner, brighter photon ring, less grey veil around the black hole, finer ring lanes around the planet.
- Water: deeper absorption and stronger reflections at steep viewing angles; the floor of shallow water stays visible.
- Host tests execute the light grid and the emitter sampling on the CPU and compare them with traced rays (`tests/test_emitters.cpp`).

## 0.2.6-alpha — 2026-12-11

- Step voxel rays with per-axis masks, test the shape boxes of a cell in one loop and skip empty cells early. GI, the deferred reflection fallback and water reflections find the same hits as in 0.2.5 at a fraction of the cost.
- Add a counterbalanced A/B runner with per-pass GPU timing, frame-aligned captures and image comparison. Cover the Nether (lava sea, crimson forest, fortress) and the End.
- Check voxel traversal against a frozen copy of the 0.2.5 implementation in the host tests, including exact ties between axes.

## 0.2.5-alpha — 2026-12-10

- Integrate a rain-only aerial medium with more mist near low-lying terrain and a soft onset around the camera.
- Composite rain haze at water interfaces and continuously through window glass. Expose rain haze density in Iris.
- Tune sky-coloured scattering, open-air exposure and diffuse fill against real lake, hillside and room captures.

## 0.2.4-alpha — 2026-12-10

- Tie direct daylight and outdoor fill to overcast conditions in both the main world and Voxy terrain.
- Separate damp material absorption from the reflected water of puddles.
- Roll off vivid highlights and warm room casts while preserving lamp cores and dark texture detail.
- Register clear and rainy captures for the same lake, distant terrain, home and workshop cameras.

## 0.2.3-alpha — 2026-12-10

- Resolve the moving patches of direct sunlight on water separately from the refracted floor. Broaden unresolved reflectance at distance and retain longer ripples in aerial views.
- Reduce the loss of warm wavelengths through shallow water and balance blue transmission. Preserve the shared near and Voxy water composition.
- Improve daylight on exposed distant slopes and leave more space between low clouds in fair weather.
- Lift End island direct lighting while preserving the procedural dark core, halo and ring structure.
- Bring water, End and cloud controls forward in the Iris settings. Add a direct water-glint brightness slider and update English and Simplified Chinese labels.

## 0.2.2-alpha — 2026-12-10

- Lower the reflectance and wide-angle sheen of green grass blades and leave soil and petals outside that adjustment.
- Break up sun glints using crossed capillary waves and roll off their most intense highlights. Reduce the shallow scattering boost and reject refraction taps that cross the shoreline or have no background.
- Simplify open-water shadow sampling and bound reflection work by view angle. Reduce duplicate wave-height evaluations.
- Add structure to the outer accretion disk, swept dust lanes and the planet's limb. Raise End island direct illumination while retaining the established shadow direction.

## 0.2.1-alpha — 2026-12-10

- Restore scattered cumulus and brighten clear sky, Voxy terrain and open-sky contacts without enabling distance fog.
- Correct the Voxy hand depth marker and preserve first-person indirect lighting.
- Use a common wavelength-dependent water composition, analytical wave slope, reflection budget and shallow-water caustics.
- Align End shadow projection and direct lighting with the black-hole position. Increase disk emission separately from the dark core and planetary haze.
- Improve temporal GI sampling and edge-aware reconstruction. Attenuate the light emitted by powered redstone dust according to its small surface area.

## 0.2.0-alpha — 2026-12-09

- Enable labPBR normals and specular materials by default. Add a bounded near-field terrain relief offset with atlas-safe sampling and fallback for flat materials.
- Meter daylight and indoor lighting separately, smooth lamp falloff and highlight transitions, and retain texture detail near black.
- Resolve local offscreen specular misses with the existing surface cache and add a second short diffuse bounce. Use block states for slabs, stair quadrants, fences, panes and iron bars.
- Separate lit and unpowered redstone wire in the material map.
- Refine planetary occlusion, dust shadows, directional disk emission and the strong-field integrator in the End.
- Compare both packs on the same world snapshot with real mod and resource-pack settings, repeatable hidden GPU rendering and controlled feature ablations.

## 0.1.4-alpha — 2026-12-09

- Place the lens, planet and ring volume at fixed End coordinates. Correct the local lens projection during the main view so turning toward the edge preserves its apparent size at a fixed field of view.

## 0.1.3-alpha — 2026-12-09

- Integrate dust through a clipped annular volume and gas emission through curved ray segments. Add bounded observer parallax and directional limb scattering to the End planet.

## 0.1.2-alpha — 2026-12-09

- Reduce concentrated glare in the black hole shadow and the brightest foreground dust. Preserve the broad halo and transparent dust lanes.

## 0.1.1-alpha — 2026-12-09

- Add a procedural End planet with a translucent dust ring. Reduce lane contrast in forward-scattered light and scatter the disk glow across the planetary limb.
- Brighten End island illumination and expose planet and ring brightness controls.
- Support visible, recorded End comparisons that leave the final shader open for inspection.

## 0.1.0-alpha — 2026-12-09

- Fork Photon at a fixed upstream commit into a separate local project.
- Add block-resolution one-bounce voxel diffuse GI and a material surface cache.
- Add half-resolution final gathering, geometry-validated history, bilateral reconstruction, and bounded 1/2/4-phase update scheduling.
- Compact temporal state into two image atlases; retain seven custom image bindings in the default path.
- Add balanced, performance and quality profiles plus Chinese / English settings.
- Adjust default daylight, tone mapping, saturation, ambient fill and exposure toward the requested visual direction.
- Add GLSL variant/link validation, executable contracts against the actual GLSL algorithms, and reproducible packaging.
- Use coherent 8×4 stable-history update tiles while retaining immediate per-pixel recovery for motion/disocclusion.
- Default to clear air and Voxy terrain distance, with sunlit cumulus clouds.
- Replace the initial End prototype with independently authored bounded Schwarzschild ray integration, optically thick disk intersections, weak-field continuation, procedural dust and adjustable local glare; include reflection-map evaluation.
- Add full-instance rendering with existing PBR packs, Punchy, HDR, Voxy and SWAY; capture five-second videos separately from FPS sampling.
- Audit exact upstream license bytes, binary asset origins, reference-file copies and long matching added-code blocks.

Validation includes 7761 executable shader checks, the GLSL variant/link matrix and real Minecraft 1.21.11 rendering. Local benchmark records contain average FPS, whole-device GPU/VRAM telemetry, file hashes and image captures. The three-version End comparison includes five-second clips; old End results are excluded from the main-world report. See README for scope and remaining visual differences.
