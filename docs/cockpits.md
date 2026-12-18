# Cockpit interiors

Each car already has its own dashboard layout (`CarModel.DASHBOARDS` / `PACK_LAYOUT`). `scripts/car/interior.gd` adds
character by era on top (table `Interior.SPEC`: style -> [era, seat cover, wheel, fascia extra]):

| Era | Cars | Look |
|---|---|---|
| vintage | classic, mini, beetle, capri, escort, estate, berlinette | veneer + chrome fascia, radio, winder handles, armrests, tartan / striped / checked / piped cloth, thin wood or bakelite wheel |
| groupb | stratos, groupb_rwd, quattro, t16, m1, r5, sixr4, celica, gtv6, pikes | bare riveted alloy fascia, toggle rows, Halda tripmeter, bucket shells, lightening-hole door cards, Momo-style wheel |
| modern | e36, gt4, integrale, impreza, evo, cossie, wrc, rally2, rally1, groups | carbon fascia and door cards, display unit, switch banks, shells with belt slots, flat-bottom wheel with paddles |
| utility | truck, suv, patrol, buggy | vinyl bench, rubber door cards, grab handle, CB radio, yellow diff-lock lever, big four-spoke wheel |

Seat cover colours come from each car's livery accent. Wheel radius, rim, spokes and hand placement follow `Interior.wheel_look`.

Preview: `tools/cockpit_render.tscn -- --cars=ventura,stiletto,marten,mule` writes `_drive` (eye), `_dash` (over the shoulder) and
`_seat` (driver's seat from the dash) PNGs. Note: the harness uses the model's raw `head` point, so a few rear-engined bodies
(scarab, gazelle, verbena, mirage) show a large seat back in front of the camera there; that was already the case before this change.
