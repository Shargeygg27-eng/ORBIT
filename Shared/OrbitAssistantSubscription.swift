import Foundation

struct OrbitSubscriptionSource: Codable, Hashable, Identifiable {
    let id: UUID
    let url: String
    var title: String
    var updatedAt: Date
}
enum OrbitSubscriptionRules {
    static func url(_ input: String) throws -> URL {
        guard input.utf8.count <= 8192, let c = URLComponents(string: input),
              c.scheme == "https", let host = c.host, !host.isEmpty,
              c.user == nil, c.password == nil, c.fragment == nil,
              let url = c.url else { throw OrbitProfile.Failure.invalid }
        return url
    }
    // A malformed or partially unsupported subscription must not silently delete
    // old profiles. Refresh is all-or-nothing for supported share-link entries.
    static func entries(_ input: String) throws -> [String] {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.utf8.count <= OrbitProfile.maxBytes else { throw OrbitProfile.Failure.tooLarge }
        if text.hasPrefix("{") { return [try OrbitProfile.single(text)] }
        let body: String
        if !text.contains("://"), let bytes = OrbitProfile.decode64(text),
           let decoded = String(data: bytes, encoding: .utf8) { body = decoded }
        else { body = text }
        var seen = Set<String>(), result: [String] = []
        for line in body.components(separatedBy: .newlines) {
            let item = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if item.isEmpty { continue }
            let valid = try OrbitProfile.single(item)
            if seen.insert(valid).inserted { result.append(valid) }
            guard result.count <= 500 else { throw OrbitProfile.Failure.tooLarge }
        }
        guard !result.isEmpty else { throw OrbitProfile.Failure.invalid }
        return result
    }
    static func diff(previous: [String], incoming: [String]) -> (added: Int, removed: Int, unchanged: Int) {
        let a = Set(previous), b = Set(incoming)
        return (b.subtracting(a).count, a.subtracting(b).count, a.intersection(b).count)
    }
}
enum OrbitAssistantIntent: String, CaseIterable {
    case recommend, security, speed, dns, subscriptions, status, engine, routing, unknown
    static func classify(_ text: String, previous: Self? = nil) -> Self {
        let s = text.lowercased().replacingOccurrences(of: "ё", with: "е")
        // No URI, arbitrary code or credential interpretation.
        if s.contains("://") || s.contains("stlth_") || s.contains("{") { return .unknown }
        if s.contains("маршрут") || s.contains("routing") || s.contains("route rules") { return .routing }
        if s.contains("ядро") || s.contains("ядра") || s.contains("движок") || s.contains("ferrum") || s.contains("mihomo") || s.contains("sing-box") || s.contains("xray") || s.contains("engine") || s.contains("ядр") { return .engine }
        if s.contains("подписк") || s.contains("обновить сервер") || s.contains("subscription") { return .subscriptions }
        if s.contains("dns") || s.contains("днс") { return .dns }
        if s.contains("безопас") || s.contains("утеч") || s.contains("kill switch") || s.contains("защит") || s.contains("security") || s.contains("leak") { return .security }
        if s.contains("медлен") || s.contains("скорост") || s.contains("пинг") || s.contains("задержк") || s.contains("speed") || s.contains("latency") || s.contains("slow") || s.contains("ping") { return .speed }
        if s.contains("сервер") || s.contains("подбер") || s.contains("подбор") || s.contains("server") { return .recommend }
        if s.contains("статус") || s.contains("подключен") || s.contains("работает vpn") || s.contains("status") || s.contains("connection") { return .status }
        if ["как", "почему", "что дальше", "что делать", "почему?", "как?"].contains(s.trimmingCharacters(in: .whitespacesAndNewlines)) { return previous ?? .unknown }
        return .unknown
    }
}


// Local social vocabulary. Exact normalized phrases avoid treating arbitrary
// profile secrets or technical commands as a conversational match.
enum OrbitSmallTalk {
    struct Entry {
        let ruLabel: String
        let enLabel: String
        let ru: String
        let en: String
        let ruReplies: [String]
        let enReplies: [String]
    }
    private static let entries: [Entry] = [
        Entry(ruLabel: "Приветствие", enLabel: "Greeting", ru: "привет|приветик|прив|превет|привяо|здарова|здорово|здаров|здравствуй|здравствуйте|хай|хей|ку|ку ку|салют|добрый день|доброе утро|добрый вечер|доброй ночи|привет орбит|привет orbit|йо|хеллоу|привет бро|привет дружище|привет как дела|привет как ты|здарова как дела|приветик как дела|ку как дела", en: "hi|hello|hey|hiya|heya|yo|sup|good morning|good afternoon|good evening|hello orbit|hey orbit|hi orbit|hello there|hey there|hi there|howdy|hi how are you|hello how are you|hey how are you", ruReplies: ["Привет! Рад тебя видеть. Чем займёмся?","Хей! Я на связи. Что хочешь узнать?","Привет! Можем поговорить или проверить твоё подключение."], enReplies: ["Hey! Good to see you. What shall we do?","Hello! I'm here. What's on your mind?","Hi! We can chat or check your VPN."]),
        Entry(ruLabel: "Как дела?", enLabel: "How are you?", ru: "как дела|как ты|как жизнь|как оно|как сам|как настроение|как твои дела|че как|чё как|ну как|как поживаешь|все норм|все нормально|ты как", en: "how are you|how is it going|how's it going|hows it going|how are things|how are you doing|how do you feel|what's up|whats up|how's life|are you okay", ruReplies: ["Всё в порядке, я готов помочь. А как у тебя?","Я на связи! Как твоё настроение?","У меня всё стабильно — в отличие от некоторых сетей. Что у тебя?"], enReplies: ["I'm ready to help. How are you?","All set here! How are things with you?"]),
        Entry(ruLabel: "Благодарность", enLabel: "Thanks", ru: "спасибо|спс|пасиба|спасибки|благодарю|большое спасибо|огромное спасибо|спасибо тебе|от души|мерси|сенкс|респект|спасибо орбит|спасибо большое|благодарочка", en: "thanks|thank you|thx|ty|thanks a lot|thank you very much|many thanks|cheers|thanks orbit|much appreciated|appreciate it", ruReplies: ["Всегда пожалуйста! 🖤","Обращайся, я рядом.","Рад, что помог!"], enReplies: ["You're welcome! 🖤","Anytime. I'm here if you need me.","Glad I could help!"]),
        Entry(ruLabel: "Прощание", enLabel: "Goodbye", ru: "пока|покеда|до свидания|до встречи|увидимся|бай|чао|спокойной ночи|доброй ночи тебе|до завтра|я пошел|я пошла|пока орбит|пока бро", en: "bye|goodbye|see you|see you later|later|good night|night|take care|bye orbit|see you tomorrow|cya|farewell", ruReplies: ["До связи! 🖤","Пока! Удачного дня.","Увидимся в ORBIT."], enReplies: ["See you! 🖤","Take care!","Until next time."]),
        Entry(ruLabel: "Кто ты?", enLabel: "Who are you?", ru: "кто ты|что ты|кто ты такой|ты кто|ты бот|ты ии|ты искусственный интеллект|ты чатгпт|ты живой|что такое орбит интеллект|как тебя зовут|твое имя|ты нейросеть", en: "who are you|what are you|are you ai|are you a bot|are you chatgpt|are you alive|what is your name|what's your name|your name|what is orbit intelligence", ruReplies: ["Я ORBIT Intelligence — локальный помощник с системой шаблонов и сетевых команд. Я не облачная языковая модель.","Я работаю прямо в ORBIT. Помогаю понять сеть и настройки; для обычного общения использую локальные шаблоны."], enReplies: ["I'm ORBIT Intelligence, an on-device, rule-based assistant. I'm not a cloud language model.","I help with ORBIT's network settings and basic conversation, locally."]),
        Entry(ruLabel: "Что умеешь?", enLabel: "Capabilities", ru: "что умеешь|что ты умеешь|что можешь|что ты можешь|помоги|помощь|что делать|расскажи о себе|как пользоваться|как пользоваться тобой|возможности|команды|что спросить|дай подсказку", en: "help|what can you do|what do you do|how can you help|show commands|commands|capabilities|help me|how to use|what can i ask|what should i ask", ruReplies: ["Могу подсказать по ядрам, DNS, безопасности, скорости, статусу VPN и подпискам. Спроси, например, «Какое ядро?»","Помогу разобраться с настройками, предложить сервер по замерам или проверить состояние VPN. Просто спроси."], enReplies: ["Ask me about VPN status, DNS, engines, routing, security or server selection.","I can explain settings, read tunnel status and suggest actions. Try asking about engines."]),
        Entry(ruLabel: "Подтверждение", enLabel: "Acknowledgement", ru: "понял|поняла|понятно|ясно|ок|окей|оке|хорошо|ладно|давай|согласен|согласна|принято|норм|отлично|круто|класс|супер", en: "ok|okay|alright|got it|understood|i see|sounds good|sure|great|cool|nice|perfect|excellent", ruReplies: ["Отлично. Если захочешь продолжить — просто спроси.","Хорошо! Что дальше?","Понял. Я на связи."], enReplies: ["Sounds good. Ask whenever you're ready.","Got it! What's next?"]),
        Entry(ruLabel: "Недовольство", enLabel: "Feedback", ru: "не понял|не поняла|непонятно|не понимаю|не то|неправильно|ошибка|плохо|не помогло|не помогает|не работает ответ|ты не понял|объясни проще", en: "i don't understand|i dont understand|not clear|wrong|not helpful|that didn't help|that didnt help|explain simply|try again|not what i meant", ruReplies: ["Уточни, что именно непонятно. Могу объяснить настройку другими словами.","Мои ответы основаны на локальных правилах. Назови конкретную настройку или ошибку, попробую помочь точнее."], enReplies: ["Tell me which part is unclear. I can try to explain it more simply.","I'm rule-based, so specific settings or error descriptions help me respond better."]),
        Entry(ruLabel: "Хорошее настроение", enLabel: "Good mood", ru: "отличные дела|у меня все хорошо|у меня все отлично|все отлично|все супер|я рад|я рада|сегодня хороший день|настроение хорошее|мне хорошо", en: "i'm good|im good|i am good|i'm fine|im fine|i am fine|i'm great|im great|feeling good|all good|doing well", ruReplies: ["Здорово! Пусть так и продолжается.","Отлично! Если понадобится помощь с ORBIT, я тут."], enReplies: ["Glad to hear it!","Great! I'm here if you need anything in ORBIT."]),
        Entry(ruLabel: "Плохое настроение", enLabel: "Not feeling great", ru: "мне грустно|грустно|плохое настроение|у меня плохой день|мне плохо|дела не очень|не очень|устал|устала|скучно", en: "i'm sad|im sad|feeling sad|bad day|not great|i'm tired|im tired|i am tired|bored|i feel bad", ruReplies: ["Жаль, что день такой. Хочешь немного поговорить или переключиться на настройки?","Понимаю. Можем просто спокойно поболтать, если хочется."], enReplies: ["Sorry it's a rough day. We can chat a little or look at ORBIT settings.","I'm here if you'd like to talk for a bit."]),
        Entry(ruLabel: "Шутка", enLabel: "Joke", ru: "расскажи анекдот|расскажи шутку|пошути|шутка|анекдот|рассмеши|давай шутку|скажи что нибудь смешное", en: "tell me a joke|joke|make me laugh|say something funny|tell a joke", ruReplies: ["Почему TCP так вежлив? Сначала здоровается, а только потом передаёт данные.","У сервера спросили, как дела. Он ответил: 200 OK.","DNS потерялся, потому что не смог разрешить свои проблемы."], enReplies: ["Why is TCP so polite? It always shakes hands first.","I asked the server how it was doing. It said: 200 OK."]),
        Entry(ruLabel: "Приватность", enLabel: "Privacy", ru: "ты онлайн|ты офлайн|ты работаешь без интернета|есть интернет у тебя|ты отправляешь данные|где хранятся сообщения|ты собираешь данные|ты читаешь мои сообщения|ты бесплатный|ты платный", en: "are you online|are you offline|do you work offline|do you send data|where are chats stored|are you free|do you collect data|do you need internet", ruReplies: ["Диалоги обрабатываются на устройстве; внешней языковой модели нет. Сетевые тесты, если ты их запускаешь, требуют интернета.","Я локальный помощник. Для общения интернет не нужен; проверки VPN используют сеть."], enReplies: ["Chat is processed on-device. Network checks, when requested, do need internet.","I don't use a cloud language model. Basic conversation works offline."])
    ]
    private static func normalize(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "ё", with: "е")
            .replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty }.joined(separator: " ")
    }
    private static let phraseIndex: [String: (label: String, replies: [String])] = {
        var result: [String: (label: String, replies: [String])] = [:]
        for entry in entries {
            for word in entry.ru.split(separator: "|") {
                let key = normalize(String(word))
                if result[key] == nil { result[key] = (entry.ruLabel, entry.ruReplies) }
            }
            for word in entry.en.split(separator: "|") {
                let key = normalize(String(word))
                if result[key] == nil { result[key] = (entry.enLabel, entry.enReplies) }
            }
        }
        return result
    }()
    static let phraseCount = phraseIndex.count
    static func reply(_ text: String) -> (label: String, text: String)? {
        guard !text.contains("://"), !text.lowercased().contains("stlth_"), !text.contains("{"), !text.contains("}"),
              let entry = phraseIndex[normalize(text)], let reply = entry.replies.randomElement() else { return nil }
        return (entry.label, reply)
    }
}


// A separate exact-match vocabulary for technical questions. No arbitrary
// user input is reflected into the chat or passed to the VPN extension.
enum OrbitAssistantTopic: String, CaseIterable {
    case memory, bridge, mtu, recovery, network, studio, address, tcp, controller, encryptedDNS
    struct Entry {
        let topic: OrbitAssistantTopic
        let ruLabel: String
        let enLabel: String
        let ru: String
        let en: String
    }
    private static let entries: [Entry] = [
        Entry(topic: .memory, ruLabel: "Память туннеля", enLabel: "Tunnel memory", ru: "память|память туннеля|сколько памяти|сколько памяти ест впн|сколько озу|сколько оперативки|сколько памяти занимает ядро|расход памяти|потребление памяти|память впн|пик памяти|оперативная память|озу туннеля", en: "memory|tunnel memory|ram|ram usage|memory usage|how much memory|how much ram|peak memory|vpn memory"),
        Entry(topic: .bridge, ruLabel: "Сетевой мост", enLabel: "Packet bridge", ru: "мост|сетевой мост|что такое мост|что такое hev|что такое outline|hev|хев|outline|аутлайн|почему hev не работает|не работает hev|hev не подключается|как переключить мост|какой мост лучше", en: "bridge|packet bridge|what is hev|what is outline|hev|outline|hev not working|hev won't connect|hev wont connect|which bridge|change bridge"),
        Entry(topic: .mtu, ruLabel: "Настройка MTU", enLabel: "MTU settings", ru: "mtu|что такое mtu|какой mtu|какой мту|мту|как настроить mtu|размер пакета|mtu wifi|mtu мобильная сеть|зачем mtu", en: "mtu|what is mtu|what mtu|mtu settings|packet size|wifi mtu|cellular mtu"),
        Entry(topic: .recovery, ruLabel: "Восстановление", enLabel: "Recovery", ru: "восстановление|автовосстановление|почему переподключается|почему переподключился|почему отключился|впн отваливается|впн не подключается|vpn не подключается|не подключается впн|впн не работает|vpn не работает|что такое self healing|самовосстановление|впн постоянно отключается|почему впн не работает", en: "recovery|self healing|vpn keeps disconnecting|vpn won't connect|vpn wont connect|vpn not working|why did vpn reconnect|why is vpn reconnecting|connection failed|reconnect"),
        Entry(topic: .network, ruLabel: "Память сети", enLabel: "Network Memory", ru: "память сети|network memory|что такое память сети|история сети|зачем память сети|как работает память сети|автовыбор по сети", en: "network memory|what is network memory|network history|how does network memory work"),
        Entry(topic: .studio, ruLabel: "ORBIT Studio", enLabel: "ORBIT Studio", ru: "орбит студио|студио|orbit studio|что такое студио|как изменить планету|как поменять землю|как поменять тему|как изменить тему|планета|кнопка земля|земля кнопка|как включить экономичный режим", en: "orbit studio|studio|what is studio|change planet|change earth|change theme|planet button|earth button|economy mode"),
        Entry(topic: .address, ruLabel: "Внешний IP", enLabel: "External IP", ru: "айпи|ip|мой ip|мой айпи|какой у меня ip|какой айпи|внешний ip|почему нет айпи|ip не определяется|айпи не определяется|почему ipv6|ipv4|ipv6", en: "ip|my ip|what is my ip|external ip|ip address|ipv4|ipv6|ip not detected"),
        Entry(topic: .tcp, ruLabel: "TCP-пинг", enLabel: "TCP latency", ru: "tcp|tcp пинг|тсп пинг|что такое tcp пинг|что значит tcp пинг|что такое пинг|как измеряется пинг|почему нет пинга|пинг сервера", en: "tcp|tcp ping|what is tcp ping|tcp latency|what is ping|server ping|no ping"),
        Entry(topic: .controller, ruLabel: "Rust-контроллер", enLabel: "Rust controller", ru: "контроллер|руст|раст|rust|rust контроллер|сетевой контроллер|что такое контроллер|как работает контроллер|orbit network controller", en: "rust controller|network controller|what is the controller|what is rust controller|orbit network controller"),
        Entry(topic: .encryptedDNS, ruLabel: "Зашифрованный DNS", enLabel: "Encrypted DNS", ru: "что такое doh|днс через https|dns over https|doh|резервный dns|резервный doh|dns кеш|днс кеш|что такое dot|что такое doq|dot|doq", en: "doh|what is doh|dns over https|fallback dns|fallback doh|dns cache|dot|doq|what is dot|what is doq")
    ]
    private static func normalized(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "ё", with: "е")
            .replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty }.joined(separator: " ")
    }
    private static let index: [String: (OrbitAssistantTopic, String, Bool)] = {
        var result: [String: (OrbitAssistantTopic, String, Bool)] = [:]
        for entry in entries {
            for word in entry.en.split(separator: "|") { result[normalized(String(word))] = (entry.topic, entry.enLabel, true) }
            for word in entry.ru.split(separator: "|") { result[normalized(String(word))] = (entry.topic, entry.ruLabel, false) }
        }
        return result
    }()
    static func match(_ input: String) -> (topic: Self, label: String, english: Bool)? {
        guard !input.contains("://"), !input.lowercased().contains("stlth_"), !input.contains("{"), !input.contains("}") else { return nil }
        guard let item = index[normalized(input)] else { return nil }
        return (item.0, item.1, item.2)
    }
}
