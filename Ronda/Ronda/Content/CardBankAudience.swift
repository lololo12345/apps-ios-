import Foundation

/// Cards of the other banks that are not for every group, written here exactly as they are there. One by one, because a word is not enough
/// to tell them (a «copa» is also a trophy); a test reads what each group gets, looking for the words that give these cards away.
extension CardBank {
    /// They are in Normal, and never come out when somebody has said «soy menor»: drinking, hangovers, driving without a licence.
    /// Those of «Fiesta» are not here: nights out, drinks and flings, that whole half is only for adults.
    static let adultsOnly: [String] = [
        // Suave
        "Yo nunca he conducido sin carné.",
        "¿Quién es más probable que se haga experto en vinos?",
        // ¿Qué prefieres?
        "Ser invisible para los mosquitos|Ser inmune a la resaca",
        "No volver a beber alcohol|No volver a tomar café",
        "Que te graben en tu peor borrachera|Que lean en voz alta tu diario de adolescente",
        // Paranoia
        "¿Quién de la mesa es más pesado cuando bebe?",
        "¿Quién de la mesa te cae mejor cuando va borracho?",
        // La Bomba
        "Marcas de cerveza",
        "Marcas de cerveza españolas",
        "Cócteles",
        "Cosas que se dicen de resaca",
        // Mímica
        "Abrir una botella de cava",
        // El Impostor
        "Fiestas y planes|Botellón",
        "Bebidas|Tinto de verano",
        "Bebidas|Sangría",
        "Bebidas|Cerveza sin alcohol",
        "Oficios raros|Catador de vinos",
        "Verano|Mojito",
        // Termómetro
        "Bebida de niño|Bebida de adulto",
        "Muy de cerveza|Muy de vino",
        // Jurado secreto
        "¿Quién es el más pesado cuando bebe?",
        "¿Quién aguanta mejor la resaca?",
        "¿Quién tiene las peores resacas?",
        "¿Quién se pone más cariñoso cuando bebe?",
        "¿Quién se pone a filosofar cuando bebe?",
        "¿Quién debe más cañas a los demás?",
        // El Dedo
        "Di 5 marcas de cerveza en 10 segundos, o bebe 2.",
        "Inventa el nombre de un cóctel con los nombres de dos jugadores y descríbelo.",
        // Confesiones
        "Tu peor resaca, en una frase.",
        "El famoso con el que te irías de cañas.",
        "La cosa más rara que has hecho borracho, versión suave.",
    ]

    /// Something is really drunk in them, so they make no sense without alcohol: «suma un chupito del ombligo de Ana».
    static let needsDrinks: [String] = [
        // El Dedo
        "Bebe 2 sin usar las manos, o bebe 3 normalmente.",
        "Bebe un sorbo del vaso de quien elijas, mirándole a los ojos.",
        "Haz un chupito de cuerpo: bebe del ombligo de quien quiera, o bebe 4.",
        "Bebe 2 sorbos del vaso de quien elijas, sin usar las manos.",
        "Bebe un chupito del ombligo de quien elijas, o bebe 4.",
        "Haz un body shot con quien quieras, o bebe 4.",
        "Haz de mesa humana: que alguien beba un chupito apoyado en tu barriga, o bebe 4.",
        "Bebe un chupito del cuerpo de quien elija la mesa, o bebe 5.",
        "Deja que alguien beba un chupito de tu ombligo, o bebe 4.",
        "Elige a dos jugadores que hagan un body shot, o beben 4 cada uno.",
        "Haz un body shot con quien elija la mesa, o bebe 4.",
        // Retos
        "{1}, lame un poco de sal de la muñeca de {2} y bebe un chupito.",
        "{1}, lame un poco de sal del cuello de {2} y bebe un chupito.",
        "{1}, bebe un sorbo de la boca de {2} (o bebe 4).",
        "{1}, bebe un trago de la boca de {2} (o bebed 4 cada uno).",
        "{1} y {2}, compartid un chupito de boca a boca (o bebed 3 cada uno).",
        "{1}, haz un body shot en el ombligo de {2}.",
        "{1}, haz un body shot del cuello de {2}, o bebe 3.",
        "{1}, haz un body shot sobre {2} (o bebe 4).",
        "{1}, haz un body shot con {2}: sal en el cuello, chupito y limón en su boca.",
        "{1}, deja que {2} haga un body shot sobre ti.",
        "{1}, túmbate y deja que {2} te haga un body shot sobre el pecho.",
        "{1}, deja que {2} beba un chupito de tu ombligo.",
        "{1}, bebe un chupito del ombligo de {2}.",
        "{1}, bebe un chupito del escote o del pecho de {2}.",
        "{1}, bebe un sorbo de la copa de {2} mirándole fijamente.",
        "{1}, bebe un sorbo de la copa de {2} mirándole a los ojos.",
        "{1}, bebe un trago del vaso de {2} sin usar las manos mientras {2} lo sujeta.",
        "{1}, deja que {2} te dé de beber un sorbo de su vaso.",
        "{1}, brinda con {2} con los brazos entrelazados y bebed a la vez.",
        "{1}, sírvele un chupito a {2} y bebéoslo con los brazos entrelazados.",
    ]
}
