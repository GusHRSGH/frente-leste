# Ostfront soldier models

Character references and art direction by Gustavo Henrique Rodrigues Santana. The links below point to the public [Soldiers collection](https://app.modddif.com/folder/01a29bd8-9d6c-76e2-9252-e752d974acf6) on Modddif. See the individual projects for their public Creative Commons terms. The game assets adapt the exported geometry and color maps with retopology, material baking, articulated hands, skin weights and distance meshes.

Each role has two appearances. Both versions use the same 39-bone skeleton and animation clips. The unit seed chooses the body once. A change in viewing distance swaps the mesh to the matching `_lod1` version. The first two riflemen reuse existing textured projects. The first Soviet tanker uses an existing mesh and a new multiview texture.

| Game asset | Source project |
| --- | --- |
| `de_rifleman` | [German rifleman](https://app.modddif.com/project/01a29bd8-b453-70a8-9263-2439b67e1f52) |
| `su_rifleman` | [su_rifleman_v1](https://app.modddif.com/project/01a2a557-ddf7-76c9-abb1-f0217e58757c) |
| `de_crew` | [de_crew_v1](https://app.modddif.com/project/01a2ab88-4f85-76cf-90ae-b5f19fd50fcf) |
| `su_crew` | [su_crew_v1](https://app.modddif.com/project/01a2a558-a8e9-759d-af6a-48b138781c7a) |
| `de_officer` | [de_officer_v1](https://app.modddif.com/project/01a2ab86-4453-73df-9294-aaf6b5309a5c) |
| `su_officer` | [su_officer_v1](https://app.modddif.com/project/01a2ab86-fe06-77ab-b674-68f810bb032b) |
| `de_medic` | [de_medic_v1](https://app.modddif.com/project/01a2ab88-390d-7619-a548-6aeb0a4ad6e6) |
| `su_medic` | [su_medic_v1](https://app.modddif.com/project/01a2a561-abd5-705d-abde-3be1d08e7a38) |
| `de_rifleman_b` | [de_rifleman_v2](https://app.modddif.com/project/01a2ab8e-3716-72fa-80b3-77c659c83624) |
| `su_rifleman_b` | [su_rifleman_v2](https://app.modddif.com/project/01a2ab8e-4e6d-779c-baef-7502ea5eac28) |
| `de_crew_b` | [de_crew_v2](https://app.modddif.com/project/01a2ab96-6bee-715c-8124-ac4c420115a2) |
| `su_crew_b` | [su_crew_v2](https://app.modddif.com/project/01a2ab96-8a20-702b-a14b-f6364d86d69b) |
| `de_officer_b` | [de_officer_v2](https://app.modddif.com/project/01a2ab98-59bc-75d8-83af-d28ef8111da0) |
| `su_officer_b` | [su_officer_v2](https://app.modddif.com/project/01a2ab98-7315-776d-9c14-e97d330214c4) |
| `de_medic_b` | [de_medic_v2](https://app.modddif.com/project/01a2ab94-9bdc-750e-b4b8-77b288cbf9de) |
| `su_medic_b` | [su_medic_v2](https://app.modddif.com/project/01a2ab94-b493-7252-b854-e01d331edcea) |
| `su_rifleman_pilotka` | [su_rifleman_pilotka_v1](https://app.modddif.com/project/01a2ab88-6db0-75d2-90e8-2442ebac8867) |
| `su_rifleman_pilotka_b` | [su_rifleman_pilotka_v2](https://app.modddif.com/project/01a2ab98-e591-751a-b33e-0931d199277f) |

The IDs refer to the in-game slots. The first German officer uses the second reference sheet. The alternate uses the first. The alternate Soviet rifleman uses the additional front and back pair in the second row of the project's reference panel.

## Updating the art

Save the original textured scene as a GLB outside the import path. Keep an untouched copy. The in-game meshes are normalized to approximately 1.76 m and face negative Z. Rebuild both detail levels together and check the material at both distances. Keep the donor rig unchanged.

After rebuilding a body, run `tools/soldier_weights.py` and then `tools/soldier_paint.py` once on it, and import again. The second one gives texture space to stretched triangles, repaints wrong backs and smeared helmets from the reference sheets, and draws the medics' armbands.

## Reference views and touch-ups

For new multiview work, compare both sides against the front and back before assigning the view slots. Skip inconsistent side views instead of mirroring equipment. Use the same reference sheet for the entire character. The following prompts are for local refinements. Inspect the result in motion before replacing a game asset.

| Area | Reference image | Prompt |
| --- | --- | --- |
| Full body | Full front view | Reconstruct the same soldier in the open-arm pose. Match his build, face, uniform, gear and left-right placement. Continue fabric through armpits, inner sleeves, crotch and tunic hem. Show woven cloth, seams and natural joint folds. Keep the full silhouette in frame, orthographic at chest height, diffuse light, plain gray background, no floor shadow. Add no weapons, lettering, medals or insignia. |
| Back | Full rear view | Match the front view's scale and pose. Preserve every strap, buckle, pouch and item on its original side. Reconstruct fabric behind the belt and field gear, collar back, nape, shoulder tops and inner legs. Show subtle wear on elbows and hems. Use an orthographic rear view with diffuse light on plain gray. No new equipment or markings. |
| Face | Face close-up from the same sheet | Preserve identity, age, facial proportions and expression. Match the reference headgear and its underside. Complete ears, jawline, chin, neck and hairline. Use fine pores, soft stubble and subtle skin color variation. Matte skin, neutral diffuse light, no added symbols, sharp shadows or glossy highlights. |
| Hands | Enlarged front and rear hand details | Keep the wrist angle and sleeve opening. Match the visible palm and back of each hand with five distinct fingers, natural thumb placement, short nails, knuckle folds, creases and slight grime. Preserve skin tone and proportions. Do not add gloves, jewelry or held objects. |
| Boots | Side view of the boots checked against the rear view | Match boot height, toe silhouette, heel and trouser overlap. Continue the soles and inner seams. Use fine leather grain, flex creases, scuffs on raised edges and restrained dry mud along the soles and trouser hems. Keep the original footwear design. No invented logos or fasteners. |
