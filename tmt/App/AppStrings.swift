//
//  AppStrings.swift
//  tmt
//
//  Text of the app itself, in the languages of the test definition. The texts
//  of the test (instructions, part titles) live in the definition JSON in
//  TMTCore, so one language choice drives both.
//

import Foundation
import TMTCore

struct AppStrings {
    var start: String
    var startPractice: String
    var startSheet: String
    var practice: String
    var done: String
    var cancel: String
    var settings: String
    var showInfo: String
    /// The study's sheet number gives no usable sheet.
    var sheetsCannotBeMade: String
    var sheetsCannotBeMadeHint: String
    var stopTest: String
    var stopTestQuestion: String
    var stopTestWarning: String
    /// "Go back to {label}": drawing, after a mistake or a stray stroke.
    var goBack: String
    /// VoiceOver: "Circle {label}".
    var circle: String
    var reached: String
    var wrongCircle: String
    /// What the moving example shows, for VoiceOver: "{sequence}" is "1, 2, 3".
    var exampleDraw: String
    var exampleTap: String
    /// Above the number counted down before a sheet.
    var getReady: String
    /// On a sheet whose time limit has passed.
    var timeIsUp: String

    var result: String
    var time: String
    var mistakes: String
    var interruptions: String
    var notCompleted: String
    var difference: String
    var ratio: String
    /// What these times can and cannot say.
    var caveat: String

    var about: [String]
    var howItWorksTitle: String
    var howItWorks: [String]
    /// The end of the page, the same in every app of the project. These four
    /// texts hold links, written in Markdown.
    var openSource: String
    var reportProblem: String
    /// For someone who does not use GitHub.
    var contact: String
    var partOfProject: String
    var licence: String

    var participantCode: String
    var participantCodePrompt: String
    /// The hand the participant answers with; the hand they write with.
    var handUsed: String
    var writingHand: String
    var left: String
    var right: String
    var both: String
    var notRecorded: String

    // Settings
    /// "{count} circles on each sheet".
    var circlesOnEachSheet: String
    var testFooter: String
    var answering: String
    var answeringFooter: String
    var inputTap: String
    var inputDraw: String
    var feedback: String
    var marksReached: String
    var soundOnReached: String
    var soundOnMistake: String
    var vibrationOnMistake: String
    var feedbackFooter: String
    var countdown: String
    var countdownFooter: String
    var researchMode: String
    var researchModeFooter: String
    var showResult: String
    var showResultFooter: String
    var sameSheets: String
    var sheetNumber: String
    var sameSheetsFooter: String
    var recordHand: String
    var recordHandFooter: String
    var timePoint: String
    /// What the time point's field and the export's choice say for no time point.
    var timePointNone: String
    var timePointFooter: String

    // Saved sessions
    var savedSessions: String
    var noSessions: String
    var noSessionsHint: String
    var export: String
    var exportFailed: String
    /// What an export is, under the choices of the export page.
    var exportAbout: String
    var exportTests: String
    var timePoints: String
    var exportDays: String
    var exportSomeDays: String
    var exportFirstDay: String
    var exportLastDay: String
    /// "{held} of {saved}": how many saved sessions the export will hold.
    var exportCount: String
    var exportSessions: String
    var exportNone: String
    var deleteAll: String
    var deleteAllQuestion: String
    var deleteAllWarning: String
    var unknownParticipant: String
    var session: String
    var participant: String
    var test: String
    var language: String
    var started: String
    var duration: String
    var device: String
    var appVersion: String
    var sheets: String
    var sheetSize: String
    var circleSize: String
    /// What touched the screen: a finger, a pencil.
    var answeredWith: String
    var finger: String
    var pencil: String
    var pointer: String
    var assistive: String
    /// A sheet that ended at its time limit, in the list of a session's sheets.
    var timeRanOut: String

    /// The warranty disclaimer is part of the MIT License, so it stays in
    /// English as the licence is written.
    let licenceAlertTitle = "MIT License"
    let licenceAlertMessage = "THE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE."
    let ok = "OK"

    /// Fills the `{name}` placeholders of `template`.
    static func fill(_ template: String, _ values: [String: String]) -> String {
        values.reduce(template) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
    }

    /// Seconds with one decimal, in the language's own notation: "25.3 s".
    func seconds(_ ms: Double, language: String) -> String {
        // Rounded here, so that a difference of a few hundredths below zero
        // is written "0.0" and not "-0.0".
        let tenths = (ms / 100).rounded()
        return ((tenths == 0 ? 0 : tenths) / 10).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: language))) + " s"
    }

    func name(of tool: TrailTool) -> String {
        switch tool {
        case .finger: finger
        case .pencil: pencil
        case .pointer: pointer
        case .assistive: assistive
        }
    }

    static func `for`(_ language: String) -> AppStrings {
        language == "it" ? .italian : .english
    }

    static let english = AppStrings(
        start: "Start",
        startPractice: "Start the practice",
        startSheet: "Start",
        practice: "Practice",
        done: "Done",
        cancel: "Cancel",
        settings: "Settings",
        showInfo: "About this test",
        sheetsCannotBeMade: "These sheets cannot be made",
        sheetsCannotBeMadeHint: "No sheet could be made from the sheet number in the settings. Choose another number.",
        stopTest: "Stop the test",
        stopTestQuestion: "Stop the test?",
        stopTestWarning: "The test ends here and cannot be continued.",
        goBack: "Go back to {label}",
        circle: "Circle {label}",
        reached: "reached",
        wrongCircle: "Wrong circle",
        exampleDraw: "Example: one line through the circles {sequence}, in this order",
        exampleTap: "Example: the circles {sequence} touched one after the other, in this order",
        getReady: "Get ready",
        timeIsUp: "Time is up",
        result: "Result",
        time: "Time",
        mistakes: "Mistakes",
        interruptions: "Interruptions",
        notCompleted: "not completed",
        difference: "Difference (second part − first part)",
        ratio: "Ratio (second part ÷ first part)",
        caveat: "There are no norms for these times. A time on a touch screen cannot be compared with a time on paper, or with a time on another device. This is not a diagnostic tool.",
        about: [
            "A trail-making test: circles to connect in order, as fast as possible. In the first part the circles hold numbers; in the second, numbers and letters to take in turn.",
            "The app is made for research. In research mode it saves every session on this device, with the time of every circle, every mistake and the line that was drawn, and exports the sessions as files.",
        ],
        howItWorksTitle: "What is different here",
        howItWorks: [
            "Every sheet is made anew. The printed sheets of the classic test are not used: the circles are placed by a published method from a number that is saved with the session, so a study can give everyone the same sheets or new ones each time.",
            "A mistake adds no penalty. It costs the time it takes to correct, as on paper.",
            "The clock runs from the moment a sheet appears to the last circle. A short countdown comes first, so that you are looking at the sheet when it appears. A sheet that is not finished after five minutes ends there, and is saved as not completed.",
            "The circle that is due counts a little outside its edge, so that a line or a touch that stops just short of it is not lost. A wrong circle is a mistake only when the circle itself is entered.",
            "The sheets differ, but their trails are of nearly the same length, which is what most changes the time a sheet takes.",
            "A phone gives a short form with 13 larger circles; an iPad the test with 25. They are two tests: a time on one says nothing about the other.",
        ],
        openSource: "This app is free and open-source software, released under the MIT License. Source code: [github.com/Open-Tests-Project/tmt-ios](https://github.com/Open-Tests-Project/tmt-ios).",
        reportProblem: "To report a bug or suggest an improvement, [open an issue](https://github.com/Open-Tests-Project/tmt-ios/issues) or [a pull request](https://github.com/Open-Tests-Project/tmt-ios/pulls) on GitHub.",
        contact: "If you do not use GitHub, write to [zsimolabs@gmail.com](mailto:zsimolabs@gmail.com).",
        partOfProject: "Part of the [Open Tests Project](https://github.com/Open-Tests-Project)",
        licence: "Licence",
        participantCode: "Participant code",
        participantCodePrompt: "Code",
        handUsed: "Hand used",
        writingHand: "Writing hand",
        left: "Left",
        right: "Right",
        both: "Both",
        notRecorded: "Not recorded",
        circlesOnEachSheet: "{count} circles on each sheet",
        testFooter: "The short form has fewer and larger circles, for a phone's screen. The two are different tests: their times cannot be compared, and each saved session says which one it was.",
        answering: "How to answer",
        answeringFooter: "Drawing is closer to the paper test. Touching asks less of the hand. The two give different times: keep them apart, as two tests. Each saved session says how it was answered.",
        inputTap: "Touching each circle",
        inputDraw: "Drawing a line",
        feedback: "During a sheet",
        marksReached: "Reached circles change colour",
        soundOnReached: "Sound on each circle",
        soundOnMistake: "Sound on a mistake",
        vibrationOnMistake: "Vibration on a mistake",
        feedbackFooter: "These choices are saved with every session.",
        countdown: "Countdown before each sheet",
        countdownFooter: "Three seconds between the instructions and the sheet, so that the participant is looking at the sheet when it appears and its clock starts. Saved with every session.",
        researchMode: "Research mode",
        researchModeFooter: "Saves every session on this device, finished or stopped, with the time of every circle. Nothing is sent anywhere: you export the files yourself.",
        showResult: "Show the result to the participant",
        showResultFooter: "When off, the participant sees only a thank-you at the end.",
        sameSheets: "Same sheets for everyone",
        sheetNumber: "Sheet number",
        sameSheetsFooter: "When on, every session shows the sheets made from this number (0 to 4294967295). When off, every session gets new sheets, and its number is saved with it.",
        recordHand: "Record the hand used",
        recordHandFooter: "Adds two questions to the start screen, for you to answer before each session: the hand the participant answers with, and the hand they write with. Both are saved with the session and can be left unanswered.",
        timePoint: "Time point",
        timePointNone: "None",
        timePointFooter: "A label saved with every session from now on, for example “before”, “after” or “2”. Leave it empty for none.",
        savedSessions: "Saved sessions",
        noSessions: "No saved sessions",
        noSessionsHint: "Sessions run in research mode appear here.",
        export: "Export",
        exportFailed: "The export could not be written.",
        exportAbout: "One zip file: the sessions table and the circles table (CSV), the sessions as they were saved (JSON), and a file that says what the export holds. Nothing is sent anywhere: you choose where the file goes.",
        exportTests: "Tests",
        timePoints: "Time points",
        exportDays: "Days",
        exportSomeDays: "Only some days",
        exportFirstDay: "From",
        exportLastDay: "To",
        exportCount: "{held} of {saved}",
        exportSessions: "Sessions in the export",
        exportNone: "No saved session matches these choices.",
        deleteAll: "Delete all",
        deleteAllQuestion: "Delete all saved sessions?",
        deleteAllWarning: "Sessions that were not exported are lost.",
        unknownParticipant: "No code",
        session: "Session",
        participant: "Participant",
        test: "Test",
        language: "Language",
        started: "Started",
        duration: "Duration",
        device: "Device",
        appVersion: "App version",
        sheets: "Sheets",
        sheetSize: "Sheet on screen",
        circleSize: "Circle on screen",
        answeredWith: "Answered with",
        finger: "Finger",
        pencil: "Apple Pencil",
        pointer: "Pointer",
        assistive: "Assistive technology",
        timeRanOut: "time ran out")

    static let italian = AppStrings(
        start: "Inizia",
        startPractice: "Inizia la prova",
        startSheet: "Inizia",
        practice: "Prova",
        done: "Fine",
        cancel: "Annulla",
        settings: "Impostazioni",
        showInfo: "Informazioni sul test",
        sheetsCannotBeMade: "Impossibile generare questi fogli",
        sheetsCannotBeMadeHint: "Dal numero dei fogli scelto nelle impostazioni non è stato possibile generare un foglio. Scegli un altro numero.",
        stopTest: "Interrompi il test",
        stopTestQuestion: "Interrompere il test?",
        stopTestWarning: "Il test finisce qui e non può essere ripreso.",
        goBack: "Torna a {label}",
        circle: "Cerchio {label}",
        reached: "raggiunto",
        wrongCircle: "Cerchio sbagliato",
        exampleDraw: "Esempio: una sola linea attraverso i cerchi {sequence}, in quest'ordine",
        exampleTap: "Esempio: i cerchi {sequence} toccati uno dopo l'altro, in quest'ordine",
        getReady: "Preparati",
        timeIsUp: "Tempo scaduto",
        result: "Risultato",
        time: "Tempo",
        mistakes: "Errori",
        interruptions: "Interruzioni",
        notCompleted: "non completata",
        difference: "Differenza (seconda parte − prima parte)",
        ratio: "Rapporto (seconda parte ÷ prima parte)",
        caveat: "Per questi tempi non esistono norme. Un tempo su touchscreen non è confrontabile con un tempo su carta, né con un tempo su un altro dispositivo. Questo non è uno strumento diagnostico.",
        about: [
            "Un test di trail making: cerchi da collegare in ordine, il più velocemente possibile. Nella prima parte i cerchi contengono numeri; nella seconda, numeri e lettere da alternare.",
            "L'app è fatta per la ricerca. In modalità ricerca salva ogni sessione su questo dispositivo, con il tempo di ogni cerchio, ogni errore e la linea tracciata, ed esporta le sessioni in file.",
        ],
        howItWorksTitle: "Che cosa c'è di diverso",
        howItWorks: [
            "Ogni foglio è nuovo. I fogli stampati del test classico non sono usati: i cerchi sono disposti con un metodo pubblicato a partire da un numero salvato con la sessione, così uno studio può dare a tutti gli stessi fogli o fogli nuovi ogni volta.",
            "Un errore non aggiunge penalità. Costa il tempo necessario a correggerlo, come su carta.",
            "Il tempo corre da quando il foglio compare fino all'ultimo cerchio. Prima c'è un breve conto alla rovescia, così stai già guardando il foglio quando compare. Un foglio non terminato dopo cinque minuti finisce lì, ed è salvato come non completato.",
            "Il cerchio da raggiungere conta anche poco oltre il suo bordo, così una linea o un tocco che si ferma appena prima non va perso. Un cerchio sbagliato è un errore solo se si entra nel cerchio stesso.",
            "I fogli sono diversi tra loro, ma i percorsi hanno quasi la stessa lunghezza, che è ciò che più cambia il tempo richiesto da un foglio.",
            "Un telefono propone una forma breve con 13 cerchi più grandi; un iPad il test con 25. Sono due test diversi: un tempo ottenuto con l'uno non dice nulla sull'altro.",
        ],
        openSource: "Questa app è software libero e open source, rilasciato con licenza MIT. Codice sorgente: [github.com/Open-Tests-Project/tmt-ios](https://github.com/Open-Tests-Project/tmt-ios).",
        reportProblem: "Per segnalare un problema o suggerire un miglioramento, [apri una segnalazione](https://github.com/Open-Tests-Project/tmt-ios/issues) o [una pull request](https://github.com/Open-Tests-Project/tmt-ios/pulls) su GitHub.",
        contact: "Se non usi GitHub, scrivi a [zsimolabs@gmail.com](mailto:zsimolabs@gmail.com).",
        partOfProject: "Parte dell'[Open Tests Project](https://github.com/Open-Tests-Project)",
        licence: "Licenza",
        participantCode: "Codice del partecipante",
        participantCodePrompt: "Codice",
        handUsed: "Mano usata",
        writingHand: "Mano di scrittura",
        left: "Sinistra",
        right: "Destra",
        both: "Entrambe",
        notRecorded: "Non registrata",
        circlesOnEachSheet: "{count} cerchi per foglio",
        testFooter: "La forma breve ha meno cerchi, più grandi, per lo schermo di un telefono. Sono due test diversi: i loro tempi non sono confrontabili, e ogni sessione salvata dice quale dei due era.",
        answering: "Come rispondere",
        answeringFooter: "Tracciare è più vicino al test su carta. Toccare richiede meno alla mano. I due modi danno tempi diversi: vanno tenuti separati, come due test. Ogni sessione salvata dice come si è risposto.",
        inputTap: "Toccando ogni cerchio",
        inputDraw: "Tracciando una linea",
        feedback: "Durante un foglio",
        marksReached: "I cerchi raggiunti cambiano colore",
        soundOnReached: "Suono a ogni cerchio",
        soundOnMistake: "Suono in caso di errore",
        vibrationOnMistake: "Vibrazione in caso di errore",
        feedbackFooter: "Queste scelte sono salvate con ogni sessione.",
        countdown: "Conto alla rovescia prima di ogni foglio",
        countdownFooter: "Tre secondi tra le istruzioni e il foglio, così il partecipante sta guardando il foglio quando compare e parte il tempo. Salvato con ogni sessione.",
        researchMode: "Modalità ricerca",
        researchModeFooter: "Salva ogni sessione su questo dispositivo, completata o interrotta, con il tempo di ogni cerchio. Nulla viene inviato: i file li esporti tu.",
        showResult: "Mostra il risultato al partecipante",
        showResultFooter: "Se disattivato, alla fine il partecipante vede solo un ringraziamento.",
        sameSheets: "Stessi fogli per tutti",
        sheetNumber: "Numero dei fogli",
        sameSheetsFooter: "Se attivo, ogni sessione mostra i fogli generati da questo numero (da 0 a 4294967295). Se disattivato, ogni sessione ha fogli nuovi, e il suo numero è salvato con la sessione.",
        recordHand: "Registra la mano usata",
        recordHandFooter: "Aggiunge due domande alla schermata iniziale, a cui rispondi tu prima di ogni sessione: la mano con cui il partecipante risponde e la mano con cui scrive. Entrambe sono salvate con la sessione e possono restare senza risposta.",
        timePoint: "Momento della rilevazione",
        timePointNone: "Nessuno",
        timePointFooter: "Un'etichetta salvata con ogni sessione da ora in poi, per esempio “prima”, “dopo” o “2”. Lasciala vuota per non usarla.",
        savedSessions: "Sessioni salvate",
        noSessions: "Nessuna sessione salvata",
        noSessionsHint: "Le sessioni svolte in modalità ricerca compaiono qui.",
        export: "Esporta",
        exportFailed: "Non è stato possibile scrivere l'esportazione.",
        exportAbout: "Un file zip: la tabella delle sessioni e la tabella dei cerchi (CSV), le sessioni come sono state salvate (JSON) e un file che dice cosa contiene l'esportazione. Niente viene inviato: scegli tu dove va il file.",
        exportTests: "Test",
        timePoints: "Momenti della rilevazione",
        exportDays: "Giorni",
        exportSomeDays: "Solo alcuni giorni",
        exportFirstDay: "Dal",
        exportLastDay: "Al",
        exportCount: "{held} di {saved}",
        exportSessions: "Sessioni nell'esportazione",
        exportNone: "Nessuna sessione salvata corrisponde a queste scelte.",
        deleteAll: "Elimina tutte",
        deleteAllQuestion: "Eliminare tutte le sessioni salvate?",
        deleteAllWarning: "Le sessioni non esportate andranno perse.",
        unknownParticipant: "Nessun codice",
        session: "Sessione",
        participant: "Partecipante",
        test: "Test",
        language: "Lingua",
        started: "Inizio",
        duration: "Durata",
        device: "Dispositivo",
        appVersion: "Versione dell'app",
        sheets: "Fogli",
        sheetSize: "Foglio sullo schermo",
        circleSize: "Cerchio sullo schermo",
        answeredWith: "Risposte date con",
        finger: "Dito",
        pencil: "Apple Pencil",
        pointer: "Puntatore",
        assistive: "Tecnologia assistiva",
        timeRanOut: "tempo scaduto")
}
