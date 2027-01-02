# Recorded responses

Responses from real servers, recorded in December 2026 by `scripts/record.sh` and replayed by the tests.

- `.grpc`: gRPC-web responses from the TransitMesh backend. Only open feeds are allowed: the script stops if a response contains data from a transit feed that is not in `open_feeds`. For the STA service alerts, see the note below the table.
- `.json`: responses from the address server, a Pelias geocoder.

The round-trip UI tests use a synthetic two-way feed with stops named Casa and Palestra. `round-trip.grpc` and `refresh-round-trip.grpc` were captured from a local core on 2 January 2027 for a departure on 3 January at 17:00 in Italy and a 9,000-second stay. `refresh-delayed.grpc` moves the arrival 15 minutes later. `return-later.grpc` is the last return moved five minutes later as a one-way response. `no-return.grpc` contains just the flag that an outbound journey was found. These fixtures contain no operator data and are independent of the public timetables recorded by the script.

## Data sources and licences

The files contain excerpts of the datasets below, processed and modified by TransitMesh. They are not the original datasets. In the address responses, the script also removes the `geocoding` metadata, the bounding boxes, the country, macroregion and `gid` fields, and `addendum`, which can contain the contact details of a venue. All other fields stay, including some that the app does not read.

| Dataset | Publisher | Licence | Attribution |
| --- | --- | --- | --- |
| Venice buses and boats (`actv-aut`, `actv-nav`): timetables, real-time predictions and vehicle positions | ACTV S.p.A. | [IODL 2.0 / CC BY (Comune di Venezia open data regulation, art. 6)](https://actv.avmspa.it/sites/default/files/Regolamento%20COdiVE_open_data.pdf) | Dati trasporto pubblico: ACTV S.p.A. / Comune di Venezia |
| National rail (`trenitalia`): timetables | Trenitalia S.p.A.; GTFS by deryclem/trenitalia-gtfs | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Dati ferroviari: Trenitalia S.p.A. / CCISS MMTIS, GTFS by deryclem/trenitalia-gtfs (CC BY 4.0) |
| Public transport in South Tyrol (`sta`): timetables | STA Strutture Trasporto Alto Adige | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | Dati trasporto pubblico: STA - Strutture Trasporto Alto Adige, via Open Data Hub (CC0) |
| Bike sharing in Senigallia (`nextbike-senigallia`) | TIER Mobility SE Filiale Italiana (nextbike) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | Dati bike sharing: Fa.Mo.Se via nextbike (CC0) |
| Bike sharing in Bergamo (`nextbike-bergamo`) | nextbike GmbH | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | Dati bike sharing: nextbike Bergamo (CC0) |
| OpenStreetMap: walking and cycling routes, street names, bicycle parking and municipalities in the `.grpc` files; streets, venues and addresses in the `.json` files | OpenStreetMap contributors | [ODbL](https://opendatacommons.org/licenses/odbl/1-0/) | [© OpenStreetMap contributors](https://www.openstreetmap.org/copyright) |
| [ANNCSU](https://www.anncsu.gov.it/): house numbers in `address-at.json` and `addresses-number.json`, with street names adapted to OpenStreetMap | Istat and Agenzia delle Entrate | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | ANNCSU, Archivio Nazionale dei Numeri Civici delle Strade Urbane, Istat e Agenzia delle Entrate |
| Who's On First: municipalities, localities and neighbourhoods in the `.json` files | Who's On First | [Who's On First licences](https://whosonfirst.org/docs/licenses/) | Who's On First, anche con dati di Quattroshapes |

The service alerts in `board-alerts.grpc`, `journeys-on-board.grpc` and `refresh-on-board.grpc` come from STA's real-time service, not from its timetable dataset. No licence was stated for that service when it was checked on 23 December 2026.

The script filters `info-own-vehicle.grpc`: its feed list keeps only the feeds in `open_feeds`. Some of them have no timetable data in these files, and some attribution lines refer to feeds that are no longer in the list.

The `timing` section of a journey plan names every feed that the server searched, including feeds that are not in `open_feeds`. It contains none of their data.
