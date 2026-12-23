import Domain
import Testing

@Test(arguments: [
    ("via roma", true), ("via ", true), ("Viale Monza", true), ("P.zza Duomo", true), ("p.le roma", true), ("v. manzoni", true),
    ("v.le trento", true), ("c.so como", true), ("Località Vela", true), ("fondamenta nove", true),
    ("museumstraße", true), ("Goethestr. 5", true), ("laubengasse meran", true), ("Dante Strasse", true),
    ("San Marco 1234", true), ("rosmini, 5", true), ("cannaregio 2300/a venezia", true),
    ("Duomo M1", false), ("Mestre Centro A1", false), ("Linea 2", false), ("fermata 243 duomo", false),
    // Still being typed: Viareggio.
    ("via", false), ("viareggio", false), ("corsico", false), ("Borgo Valsugana", false), ("ospedale rovereto", false),
    ("milano centrale", false), ("", false),
])
func addressesComeFirst(text: String, isAddress: Bool) {
    #expect(text.looksLikeAddress == isAddress)
}
