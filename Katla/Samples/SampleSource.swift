#if DEBUG
import Foundation

/// Invented pages in the site's markup, for tests and screenshots. No real entries.
/// Titles, counts and most entries are the ones in design/fixtures.json.
final class SampleSource: PageSource {
    /// A state to hold the app in for a picture or a test: "list-loading", "list-failed", "loading",
    /// "failed" or "empty". A channel's topics are a list; the channels themselves have
    /// "channels-loading" and "channels-failed", and "channels-long" for more than fit a screen.
    private let state: String?

    init(state: String? = nil) {
        self.state = state
    }

    func page(at path: SitePath) async throws -> SourcePage {
        let isChannels = path == Channel.listPath
        let isList = path.isChannel || Feed.allCases.contains { $0.path == path }
        switch state {
        case "list-loading" where isList, "loading" where !isList && !isChannels,
             "channels-loading" where isChannels:
            try await Task.sleep(for: .seconds(3600))
        case "list-failed" where isList, "failed" where !isList && !isChannels, "channels-failed" where isChannels:
            throw PageError.offline
        case "empty" where !isList && !isChannels:
            let html = #"<h1 id="title" data-title="\#(Self.topics[0].0)"></h1><ul id="entry-item-list"></ul>"#
            return SourcePage(path: path, html: html)
        default: break
        }
        if isChannels {
            // With 21 more, which sort after the others, the list is about as long as the site's.
            let more = state == "channels-long" ? Self.moreChannels : []
            return SourcePage(path: path, html: Self.channelsHTML(Self.channels + more))
        }
        if path.isChannel { return SourcePage(path: path, html: try Self.channelHTML(at: path)) }
        if path.value.hasPrefix("/autocomplete/query") {
            return SourcePage(path: path, html: Self.completions(for: path))
        }
        if path.value.hasPrefix("/son-entryleri") {
            return SourcePage(path: path, html: Self.authorHTML)
        }
        let html = switch path.value {
        case "/basliklar/gundem": Self.feed
        case "/basliklar/bugun/1": Self.today
        case "/debe": Self.debe
        case "/basliklar/olay": Self.olay
        default: Self.topicHTML(at: path)
        }
        return SourcePage(path: path, html: html)
    }

    /// The invented titles and names that hold the words asked for.
    private static func completions(for path: SitePath) -> String {
        let term = URLComponents(url: path.url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value ?? ""
        let answer = [
            "Titles": topics.map(\.0).filter { $0.contains(term) },
            "Nicks": ["kitap kurdu", "kitapsiz kalan", "ornek yazar"].filter { $0.contains(term) }
        ]
        let data = try! JSONSerialization.data(withJSONObject: answer)
        return String(decoding: data, as: UTF8.self)
    }

    /// Invented entries under their titles, the same for every name.
    private static let authorHTML = [
        ("katlanan telefonla kitap okumak", 1, "açınca iki sayfa, kapatınca cep kitabı.", "25.12.2026 09:14", 42),
        ("formula 1", 3, "pazar günü sesini kısıp açık bıraktığın tek yayın.", "25.12.2026 11:05", 8),
        ("bozuk şemsiyeyi atamamak", 7, "üç teli kırık, bir yanı sarkık, ama hâlâ kapının arkasında.", "25.12.2026 10:58", 6)
    ].map { title, number, body, date, favorites in
        """
        <h1 id="title" data-title="\(title)" data-slug="ornek-baslik" data-id="\(number)"></h1>
        <ul id="entry-item-list">
          <li data-id="\(700 + number)" data-author="ornek yazar" data-favorite-count="\(favorites)">
            <div class="content">\(body)</div>
            <footer><a class="entry-date permalink" href="/entry/\(700 + number)">\(date)</a></footer>
          </li>
        </ul>
        """
    }.joined()

    static let feed = list(topics.enumerated().map { index, topic in
        item("/ornek-baslik--\(index + 1)?a=popular", "\(topic.0) <small>\(topic.1)</small>")
    })

    /// The fixtures have no list of today's topics, so this is the other one backwards.
    private static let today = list(topics.enumerated().reversed().map { index, topic in
        item("/ornek-baslik--\(index + 1)?day=2026-12-25", "\(topic.0) <small>\(topic.1)</small>")
    })

    /// Followed topics: three with something new, one without.
    static let olay = #"<ul class="topic-list">"#
        + [(2, "2"), (21, "1"), (6, "1")].map { number, count in
            #"<li class="new-update"><a href="/ornek-baslik--\#(number)?a=tracked&snapshot=1">"#
                + "\(topics[number - 1].0) <small>\(count)</small></a></li>"
        }.joined()
        + #"<li><a class="empty-index-item" href="/ornek-baslik--3?a=tracked&snapshot=1">formula 1</a></li></ul>"#

    private static let debe = list(debeTitles.enumerated().map { index, title in
        item("/entry/\(900 + index)", #"<span class="caption">\#(title)</span>"#)
    })

    private static func item(_ href: String, _ content: String) -> String {
        #"<li><a href="\#(href)">\#(content)</a></li>"#
    }

    /// The site puts ad slots between the topics; the parser has to skip them.
    private static func list(_ items: [String]) -> String {
        #"<ul class="topic-list partial" data-timestamp="0">"# + items.prefix(3).joined()
            + #"<li class="index-sponsored-slot" data-ad-unit="x" style="">reklam</li>"#
            + items.dropFirst(3).joined() + "</ul>"
    }

    private static func topicHTML(at path: SitePath) -> String {
        let parts = URLComponents(url: path.url, resolvingAgainstBaseURL: false)
        let requested = parts?.queryItems?.first { $0.name == "p" }?.value.flatMap(Int.init)
        let title: String
        if let match = path.value.firstMatch(of: /--(\d+)/), let number = Int(match.1), topics.indices.contains(number - 1) {
            title = topics[number - 1].0
        } else if let match = path.value.firstMatch(of: /--(\d+)/), let number = Int(match.1),
                  channelTopics.indices.contains(number - 101) {
            title = channelTopics[number - 101].0
        } else if let match = path.value.firstMatch(of: /\/entry\/(\d+)/), let number = Int(match.1),
                  debeTitles.indices.contains(number - 900) {
            title = debeTitles[number - 900]
        } else {
            title = parts?.queryItems?.first { $0.name == "q" }?.value?.replacing("+", with: " ") ?? topics[0].0
        }
        if title == topics[0].0 {
            return topic.replacing(#"data-currentpage="2""#, with: "data-currentpage=\"\(requested ?? 2)\"")
        }
        let items = (entries[title] ?? otherEntries).enumerated().map { index, entry in
            """
            <li data-id="\(200 + index)" data-author="\(entry.1)" data-favorite-count="\(entry.3)">
              <div class="content">\(entry.0)</div>
              <footer><a class="entry-date permalink" href="/entry/\(200 + index)">\(entry.2)</a></footer>
            </li>
            """
        }
        return """
        <h1 id="title" data-title="\(title)"></h1>
        <div class="pager" data-currentpage="\(requested ?? 1)" data-pagecount="3"></div>
        <ul id="entry-item-list">\(items.joined())</ul>
        """
    }

    /// The channels of design/screens/channels.png, in no order of ours, at addresses made the way
    /// the site makes them: no Turkish letters, and a space for the hyphen.
    static let channels: [Channel] = [
        ("spor", "spor", "maçlar, transferler, tribün muhabbetleri"),
        ("siyaset", "siyaset", "gündemin ağır kısmı"),
        ("bilim", "bilim", "merak edenlere"),
        ("yemek-içmek", "yemek%20icmek", "tarifler, mekânlar, çay saati"),
        ("edebiyat", "edebiyat", "okuyanlar ve okuyacak olanlar"),
        ("teknoloji", "teknoloji", "aletler, yazılımlar, güncellemeler"),
        ("ilişkiler", "iliskiler", "iki kişilik meseleler"),
        ("seyahat", "seyahat", "yol notları ve bavul derdi")
    ].map { name, address, description in
        Channel(name: "#" + name, description: description, path: SitePath(href: "/basliklar/kanal/" + address)!)
    }

    /// The five of design/screens/list-menu-pinned.png, the first pinned first.
    static let pinned = ["#spor", "#teknoloji", "#bilim", "#edebiyat", "#yemek-içmek"]
        .compactMap { name in channels.first { $0.name == name } }

    private static let moreChannels = (1...21).map { number in
        let name = "zz-deneme-\(number < 10 ? "0" : "")\(number)"
        return Channel(name: "#" + name, description: "deneme kanalı", path: SitePath(href: "/basliklar/kanal/" + name)!)
    }

    private static func channelsHTML(_ channels: [Channel]) -> String {
        #"<ul id="channel-follow-list" data-login-url="/giris">"# + channels.map {
        """
        <li>
          <button type="button" class="channel-button" data-follow-url="" data-followed="false">takip et</button>
          <h3><a class="index-link" href="\($0.path.value)" title="\($0.description)">\($0.name)</a></h3>
          <p>\($0.description)</p>
        </li>
        """
        }.joined() + "</ul>"
    }

    /// #teknoloji is design/screens/channel.png and #seyahat is channel-empty.png. #spor has two
    /// pages, with rows the site gives no number, and one topic that is on both.
    private static func channelHTML(at path: SitePath) throws -> String {
        guard let channel = channels.first(where: { path.value.split(separator: "?")[0] == $0.path.value[...] })
        else { throw PageError.notFound }
        let second = path.pageNumber == 2
        let numbers: [Int] = switch channel.name {
        case "#teknoloji": [1, 101, 102, 103]
        case "#spor": second ? [105, 109, 110] : [104, 105, 106, 107, 108]
        case "#seyahat": []
        // Long, with the long entry's topic near the top, for scrolling and folding.
        case "#edebiyat": [5, 6, 7, 10] + Array(1...4) + [8, 9] + Array(11...24)
        default: [5, 6, 7]
        }
        let items = numbers.map { number in
            let (title, count) = number > 100 ? channelTopics[number - 101] : topics[number - 1]
            let counter = count.isEmpty ? "" : " <small>\(count)</small>"
            return item("/ornek-baslik--\(number)?day=2026-12-25", title + counter)
        }
        let more = channel.name == "#spor" && !second
            ? #"<a class="index-link" id="quick-index-continue-link" href="\#(channel.path.value)?p=2">devamı</a>"#
            : ""
        return #"<nav id="partial-index"><h2 title="\#(channel.name)">\#(channel.name)</h2>"#
            + list(items) + more + "</nav>"
    }

    /// Topics only the channels have, numbered from 101. No number where the text is empty.
    private static let channelTopics: [(String, String)] = [
        ("klavyenin arasına giren kırıntı", "41"),
        ("güncellemeyi yarına ertelemek", "23"),
        ("şarj kablosunun hep kısa gelmesi", "17"),
        ("derbi sabahı forma ütülemek", "212"),
        ("halı sahada kaleye geçmek", ""),
        ("maç bitmeden stattan çıkmak", "34"),
        ("eski bir kadroyu ezbere saymak", ""),
        ("yokuşu bisikletten inmeden çıkmak", "9"),
        ("tribünde çekirdek çitlemek", "18"),
        ("spor salonuna yazılıp gitmemek", ""),
    ]

    private static let topics: [(String, String)] = [
        ("katlanan telefonla kitap okumak", "128"),
        ("sabah vapurunda çay içmek", "94"),
        ("formula 1", "2,1b"),
        ("evde ekmek yapmanın püf noktaları", "61"),
        ("satrançta vezir feda etmenin verdiği o tarifsiz ve kısa süren mutluluk", "26"),
        ("trende cam kenarı", "15"),
        ("bozuk şemsiyeyi atamamak", "12"),
        ("yağmurdan sonra toprak kokusu", "73"),
        ("gece yarısı acıkmak", "52"),
        ("kütüphanede uyuyakalmak", "44"),
        ("kayıp eldivenin teki", "19"),
        ("eski radyolardan çıkan cızırtı", "8"),
        ("pazar sabahı kahvaltısı", "37"),
        ("mahalle fırınından sıcak simit almak", "33"),
        ("pencere önünde uyuyan kedi", "86"),
        ("asansörde hava durumundan bahsetmek", "21"),
        ("çekmecedeki tanımadığın anahtar", "17"),
        ("defterin ilk sayfasına yazamamak", "40"),
        ("kışın dondurma yemek", "29"),
        ("ıslak çorapla eve dönmek", "14"),
        ("bir kitabı yarıda bırakmanın verdiği suçluluk duygusu", "58"),
        ("komşudan gelen piyano sesi", "11"),
        ("ütüyü fişte unuttum mu şüphesi", "65"),
        ("ilk karın sessizliği", "23"),
    ]

    private static let debeTitles = [
        "pazar sabahı kahvaltısı",
        "mahalle fırınından sıcak simit almak",
        "pencere önünde uyuyan kedi",
        "asansörde hava durumundan bahsetmek",
        "çekmecedeki tanımadığın anahtar",
        "defterin ilk sayfasına yazamamak",
        "kışın dondurma yemek",
        "ıslak çorapla eve dönmek",
        "bir kitabı yarıda bırakmanın verdiği suçluluk duygusu",
        "komşudan gelen piyano sesi",
        "ütüyü fişte unuttum mu şüphesi",
        "ilk karın sessizliği",
    ]

    private static let entries: [String: [(String, String, String, Int)]] = [
        // Long, with links at the start of paragraphs, for the tests that fold while reading it.
        "kütüphanede uyuyakalmak": [
            (#"akşamüstü pencerenin yanındaki masaya oturdum, niyetim yalnızca bir bölüm okuyup kalkmaktı. ışık yumuşaktı, sandalye de fena değildi.<br><br><a class="b" href="/?q=uyku">rafların arası</a> hâlâ aklımda: ikinci sayfanın ortasında aynı cümleyi üç kere okuduğumu fark ettim. göz kapaklarım ağırlaşıyor, satırlar birbirine karışıyordu.<br><br>görevli abla yanımdan geçerken çantamı toparlamamı söylemedi, yalnızca gülümsedi. alışkın belli ki.<br><br>ikinci sayfanın ortasında aynı cümleyi üç kere okuduğumu fark ettim. göz kapaklarım ağırlaşıyor, satırlar birbirine karışıyordu.<br><br><a class="b" href="/?q=uyku">okuma salonu</a> hâlâ aklımda: görevli abla yanımdan geçerken çantamı toparlamamı söylemedi, yalnızca gülümsedi. alışkın belli ki.<br><br>akşamüstü pencerenin yanındaki masaya oturdum, niyetim yalnızca bir bölüm okuyup kalkmaktı. ışık yumuşaktı, sandalye de fena değildi.<br><br>görevli abla yanımdan geçerken çantamı toparlamamı söylemedi, yalnızca gülümsedi. alışkın belli ki.<br><br><a class="b" href="/?q=uyku">kapanış zili</a> hâlâ aklımda: akşamüstü pencerenin yanındaki masaya oturdum, niyetim yalnızca bir bölüm okuyup kalkmaktı. ışık yumuşaktı, sandalye de fena değildi.<br><br>ikinci sayfanın ortasında aynı cümleyi üç kere okuduğumu fark ettim. göz kapaklarım ağırlaşıyor, satırlar birbirine karışıyordu."#,
             "ornek yazar", "25.12.2026 12:00", 5),
        ],
        "sabah vapurunda çay içmek": [
            ("vapur iskeleden ayrılırken bardağın camında oluşan buğu, sabahın en iyi haberi.",
             "son vagon", "25.12.2026 07:52", 12),
        ],
        "formula 1": [
            ("pazar günü sesini kısıp açık bıraktığın tek yayın.",
             "ornek yazar", "25.12.2026 11:05", 8),
        ],
        "evde ekmek yapmanın püf noktaları": [
            ("hamuru acele ettirmeyeceksin. gerisi un, su, tuz ve biraz da sabır.",
             "kahvalti masasi", "25.12.2026 08:10", 21),
        ],
        "satrançta vezir feda etmenin verdiği o tarifsiz ve kısa süren mutluluk": [
            ("rakip iki dakika düşünür, sen o iki dakikada dünyanın en zeki insanısındır. sonrası genelde hüsran.",
             "kagit kokusu", "25.12.2026 09:40", 33),
        ],
        "trende cam kenarı": [
            ("kitabı açarsın, ilk tünele kadar tek satır okumazsın.",
             "son vagon", "25.12.2026 10:20", 19),
        ],
        "bozuk şemsiyeyi atamamak": [
            ("üç teli kırık, bir yanı sarkık, ama hâlâ kapının arkasında.",
             "ornek yazar", "25.12.2026 10:58", 6),
        ],
    ]

    /// Long enough to scroll, for the topics the fixtures have no entries for.
    private static let otherEntries: [(String, String, String, Int)] = [
        ("bunu ilk fark ettiğimde küçük bir ayrıntı sanmıştım, sonra günün geri kalanını düşünerek geçirdim. "
            + "insan alıştığı şeyin değerini ancak bir gün eksik kalınca anlıyor. o yüzden artık acele etmiyorum, "
            + "oturup tadını çıkarıyorum. kimseye de anlatmaya çalışmıyorum, anlayan zaten anlıyor.",
         "ornek yazar", "25.12.2026 08:41", 14),
        ("katılıyorum ama bir şartla: yanında sıcak bir şey olacak. yoksa aynı tadı vermiyor, denedim.",
         "son vagon", "25.12.2026 09:05", 3),
        ("dün akşam yine başıma geldi. bu sefer hazırlıklıydım, yine de şaşırdım. bazı şeyler her seferinde "
            + "ilk kez oluyormuş gibi hissettiriyor ve bundan şikayet edecek halim yok.",
         "kahvalti masasi", "25.12.2026 10:12", 0),
        ("yıllardır aynı yerde, aynı saatte. değişen tek şey benim ona bakışım oldu.",
         "kagit kokusu", "25.12.2026 11:30", 27),
    ]

    static let topic = """
    <h1 id="title" data-title="katlanan telefonla kitap okumak" data-id="1" data-slug="ornek-baslik">
      <a href="/ornek-baslik--1"><span>katlanan telefonla kitap okumak</span></a>
    </h1>
    <div class="pager" data-currentpage="2" data-pagecount="13"></div>
    <ul id="entry-item-list">
      <template data-device="x"><div class="content">reklam</div></template>
      <li data-id="101" data-author="ornek yazar" data-favorite-count="42">
        <div class="content">
          açınca iki sayfa, kapatınca cep kitabı. sol tarafta başlıklar, sağ tarafta yazı durunca
          insan gerçekten okuduğunu hissediyor.<br><br>(bkz: <a class="b" href="/?q=cep+kitab%C4%B1">cep kitabı</a>)
        </div>
        <footer><a class="entry-date permalink" href="/entry/101">25.12.2026 09:14</a></footer>
      </li>
      <li data-id="102" data-author="vapur martisi" data-favorite-count="7">
        <div class="content">
          vapurda denedim. tek elle kapalı okuyup, oturacak yer bulunca açıyorsun. kaldığın yer
          kaybolmuyorsa tadından yenmez.
        </div>
        <footer><a class="entry-date permalink" href="/entry/102">25.12.2026 09:31 ~ 09:40</a></footer>
      </li>
      <li data-id="103" data-author="kagit kokusu" data-favorite-count="0">
        <div class="content">
          kağıdın yerini tutmaz diyenlerdenim ama şunu da kabul edeyim: gece lambasız okumak için
          bundan iyisi yok. yine de kenarına not alamadığım bir şeye kitap diyemiyorum.<br>
          ayrıntılı bir karşılaştırma için: <a class="url" href="https://example.com/okuma">example.com</a>
        </div>
        <footer><a class="entry-date permalink" href="/entry/103">25.12.2026 10:02</a></footer>
      </li>
      <li data-id="104" data-author="uzun lafin kisasi" data-favorite-count="118">
        <div class="content">
          yarı katlayıp masaya koyunca kitap standına dönüşüyor. çay iki elle içilebiliyor. mesele kapanmıştır.
        </div>
        <footer><a class="entry-date permalink" href="/entry/104">25.12.2026 11:47</a></footer>
      </li>
      <li data-id="105" data-author="kahvalti masasi" data-favorite-count="17">
        <div class="content">
          ekranı ortadan katlayınca masada kendi kendine duruyor. kahvaltıda iki elim boş okuyorum, ekmek kırıntısı da kitaba düşmüyor.
        </div>
        <footer><a class="entry-date permalink" href="/entry/105">25.12.2026 10:31</a></footer>
      </li>
      <li data-id="106" data-author="son vagon" data-favorite-count="9">
        <div class="content">
          metroda tek elle kapalı, eve varınca açık. aynı cümleden devam ediyorsun, işin güzel yanı bu.
        </div>
        <footer><a class="entry-date permalink" href="/entry/106">25.12.2026 10:47</a></footer>
      </li>
    </ul>
    """
}
#endif
