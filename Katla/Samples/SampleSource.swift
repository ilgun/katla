#if DEBUG
import Foundation

/// Invented pages in the site's markup, for tests and screenshots. No real entries.
final class SampleSource: PageSource {
    func page(at path: SitePath) async throws -> SourcePage {
        let isFeed = path.value.hasPrefix("/basliklar") || path.value == "/debe"
        return SourcePage(path: path, html: isFeed ? Self.feed : Self.topic)
    }

    static let feed: String = {
        let topics = [
            ("katlanan telefonla kitap okumak", "128"), ("sabah vapurunda çay içmek", "94"),
            ("formula 1", "2,1b"), ("evde ekmek yapmanın püf noktaları", "61"),
            ("komşunun hiç susmayan papağanı", "57"), ("yağmurlu günde bisiklete binmek", "43"),
            ("ilk maaşla alınan ilk şey", "212"), ("çalar saati beş dakika ertelemek", "38"),
            ("satrançta vezir feda etmenin verdiği o tarifsiz ve kısa süren mutluluk", "26"),
            ("kütüphanede fısıldayarak kavga etmek", "19"), ("soğuyan kahveyi yine de içmek", "77"),
            ("trende cam kenarı", "15"), ("pazarda domates seçme sanatı", "33"),
            ("bozuk şemsiyeyi atamamak", "12")
        ]
        let items = topics.enumerated().map { index, topic in
            #"<li><a href="/ornek-baslik--\#(index + 1)?a=popular">\#(topic.0) <small>\#(topic.1)</small></a></li>"#
        }
        return #"<ul class="topic-list partial" data-timestamp="0">"# + items.prefix(3).joined()
            + #"<li class="index-sponsored-slot" data-ad-unit="x" style="">reklam</li>"#
            + items.dropFirst(3).joined() + "</ul>"
    }()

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
    </ul>
    """
}
#endif
