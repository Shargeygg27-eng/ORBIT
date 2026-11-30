import Foundation
@main struct AssistantSubscriptionChecks {
    static func main() throws {
        let a = "vless://id@example.org:443#A", b = "trojan://pass@example.net:443#B"
        let list = try OrbitSubscriptionRules.entries(a+"\n"+b+"\n"+a)
        precondition(list == [a,b])
        precondition(try! OrbitSubscriptionRules.entries(Data((a+"\n"+b).utf8).base64EncodedString()) == [a,b])
        do { _ = try OrbitSubscriptionRules.entries(a+"\nunsupported://bad"); fatalError("accepted partial refresh") } catch {}
        do { _ = try OrbitSubscriptionRules.entries(""); fatalError("accepted empty refresh") } catch {}
        do { _ = try OrbitSubscriptionRules.url("http://example.org"); fatalError("accepted HTTP") } catch {}
        let diff = OrbitSubscriptionRules.diff(previous: [a], incoming: [b])
        precondition(diff.added == 1 && diff.removed == 1 && diff.unchanged == 0)
        precondition(OrbitAssistantIntent.classify("Подбери сервер") == .recommend)
        precondition(OrbitAssistantIntent.classify("Почему VPN медленный?") == .speed)
        precondition(OrbitAssistantIntent.classify("Проверь безопасность") == .security)
        precondition(OrbitAssistantIntent.classify("как?", previous: .dns) == .dns)
        precondition(OrbitAssistantIntent.classify("stlth_secret") == .unknown)
        precondition(OrbitAssistantIntent.classify("vless://secret") == .unknown)
        precondition(OrbitAssistantIntent.classify("Какое ядро?") == .engine)
        precondition(OrbitAssistantIntent.classify("Маршрутизация") == .routing)
        precondition(OrbitSmallTalk.phraseCount >= 200)
        precondition(OrbitSmallTalk.reply("ПрИвЕт!")?.label == "Приветствие")
        precondition(OrbitSmallTalk.reply("hello")?.label == "Greeting")
        precondition(OrbitSmallTalk.reply("Спасибо!")?.label == "Благодарность")
        precondition(OrbitSmallTalk.reply("привет vless://secret") == nil)
        precondition(OrbitSmallTalk.reply("Какое ядро?") == nil)
        precondition(OrbitAssistantTopic.match("Память туннеля!")?.topic == .memory)
        precondition(OrbitAssistantTopic.match("HEV not working")?.english == true)
        precondition(OrbitAssistantTopic.match("vless://secret") == nil)
        precondition(OrbitAssistantTopic.match("как изменить планету")?.topic == .studio)
        precondition(OrbitAssistantIntent.classify("check security") == .security)
        precondition(OrbitAssistantIntent.classify("which engine") == .engine)
        print("Assistant and subscription checks passed")
    }
}
