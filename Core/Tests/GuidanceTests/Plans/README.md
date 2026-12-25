# Recorded plans

Real backend responses in the JSON format of the web app, recorded in December 2026. Each file contains a plan and the trips for its rides. Some files also contain the trips of alternative departures. The live guidance tests of the web app use the same plans (`web/src/guidance/fixtures` in the backend repository).

| File | Journey |
| --- | --- |
| `mestre-venezia-4l` | Central Mestre to Piazzale Roma: 447 m walk, bus 4L at 16:58, 7 stops, arrival at 17:11, 106 m walk |
| `mestre-rialto-4l-boat` | The same bus, then a 414 m walk and the line 2 boat at 17:22 to Rialto |
| `rovereto-marco-1` | Rovereto to Marco: bus 1 at 16:35, 17 stops, arrival at 16:55. The feed has no real-time data |
| `rovereto-rosmini-walk` | Walk from Rovereto station to Piazza Rosmini, with underpasses and stairs |
| `trento-rovereto-train` | Trento to Rovereto: train 16667 at 09:37 on 24 December, one intermediate stop, arrival at 09:52. The route geometry follows the railway |

## Data sources and licences

The transit data comes from open feeds only. For the STA service alert, see the note below the table. The files contain excerpts of the datasets below, processed and modified by TransitMesh. They are not the original datasets.

| Dataset | Publisher | Licence | Attribution |
| --- | --- | --- | --- |
| Venice buses and boats (`actv-aut`, `actv-nav`), in the two `mestre` files | ACTV S.p.A. | [IODL 2.0 / CC BY (Comune di Venezia open data regulation, art. 6)](https://actv.avmspa.it/sites/default/files/Regolamento%20COdiVE_open_data.pdf) | Dati trasporto pubblico: ACTV S.p.A. / Comune di Venezia |
| Urban buses in Trentino (`tt-urbano`), in `rovereto-marco-1` | Trentino trasporti S.p.A. | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Dati trasporto pubblico: Trentino trasporti S.p.A. (CC BY 4.0) |
| Public transport in South Tyrol (`sta`), including Trenitalia regional trains, in `trento-rovereto-train` | STA Strutture Trasporto Alto Adige (altoadigemobilità) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | Dati trasporto pubblico: STA - Strutture Trasporto Alto Adige, via Open Data Hub (CC0) |
| OpenStreetMap: walking routes and street names, in all files | OpenStreetMap contributors | [ODbL](https://opendatacommons.org/licenses/odbl/1-0/) | [© OpenStreetMap contributors](https://www.openstreetmap.org/copyright) |

The service alert in `trento-rovereto-train` comes from STA's real-time service, not from its timetable dataset. No licence was stated for that service when it was checked on 23 December 2026.
