import Foundation

enum VocabCatalog {
    static let packs: [VocabPack] = [
        pack(
            id: "animals",
            title: "Animals",
            blurb: "A plain list, if you want one. The patterns do not depend on it.",
            rows: [
                ("perro", "dog"),
                ("gato", "cat"),
                ("caballo", "horse"),
                ("pájaro", "bird"),
                ("pez", "fish"),
                ("vaca", "cow"),
                ("oveja", "sheep"),
                ("pollo", "chicken"),
                ("león", "lion"),
                ("oso", "bear"),
                ("conejo", "rabbit"),
                ("tortuga", "turtle")
            ]
        ),
        pack(
            id: "food",
            title: "Food",
            blurb: "Everyday food words. Turn this on only if you want the list.",
            rows: [
                ("pan", "bread"),
                ("agua", "water"),
                ("café", "coffee"),
                ("leche", "milk"),
                ("arroz", "rice"),
                ("frijoles", "beans"),
                ("pescado", "fish as food"),
                ("manzana", "apple"),
                ("queso", "cheese"),
                ("huevo", "egg"),
                ("sopa", "soup"),
                ("pollo", "chicken as food")
            ]
        ),
        pack(
            id: "house",
            title: "House",
            blurb: "Rooms and objects at home. Separate from the repair words.",
            rows: [
                ("casa", "house"),
                ("cocina", "kitchen"),
                ("baño", "bathroom"),
                ("habitación", "bedroom or room"),
                ("puerta", "door"),
                ("ventana", "window"),
                ("mesa", "table"),
                ("silla", "chair"),
                ("cama", "bed"),
                ("llave", "key"),
                ("luz", "light"),
                ("jardín", "garden")
            ]
        ),
        pack(
            id: "construction",
            title: "Construction and repairs",
            blurb: "Ceiling, wall, floor, the leak, the contractor, and the question you actually ask.",
            rows: [
                ("techo", "ceiling"),
                ("pared", "wall"),
                ("piso", "floor"),
                ("gotera", "leak from the ceiling"),
                ("fuga", "leak from a pipe"),
                ("contratista", "contractor"),
                ("plomero", "plumber"),
                ("presupuesto", "estimate or quote"),
                ("humedad", "dampness"),
                ("mojado", "wet"),
                ("arreglar", "to fix"),
                ("roto", "broken"),
                ("pintura", "paint"),
                ("herramienta", "tool"),
                ("tubería", "pipe"),
                ("cuándo puede terminar", "when can you finish")
            ]
        )
    ]

    static func pack(id: String) -> VocabPack? {
        packs.first { $0.id == id }
    }

    private static func pack(id: String, title: String, blurb: String, rows: [(String, String)]) -> VocabPack {
        VocabPack(
            id: id,
            title: title,
            blurb: blurb,
            items: rows.map { spanish, english in
                VocabItem(
                    id: "\(id)-\(AnswerCheck.normalize(spanish))",
                    packID: id,
                    spanish: spanish,
                    english: english,
                    detail: "\(spanish) — \(english)"
                )
            }
        )
    }
}
