#!/bin/sh
set -eu
mkdir -p public
base64 -d site.tar.xz.b64 > /tmp/warp-site.tar.xz
printf '%s\n' 'ead108385150c85fb3a6f8b8fd49410f69d9b40d99661115348bb0565bd2a0b9  /tmp/warp-site.tar.xz' | sha256sum -c -
tar -xJf /tmp/warp-site.tar.xz -C public
origin=${RENDER_EXTERNAL_URL:-https://warpdigitalking.onrender.com}
origin=${origin%/}
for f in public/index.html public/en/index.html public/robots.txt public/sitemap.xml; do
  sed -i "s|https://warpdigitalking.pages.dev|$origin|g" "$f"
done
test -s public/index.html
test -s public/en/index.html
test -s public/google73a29a8ee3329290.html

# WARP GLOBAL SEO 2027: deterministic, dependency-free static-site enhancement.
python3 - "$origin" <<'PY'
from pathlib import Path
from html import escape, unescape
from html.parser import HTMLParser
from urllib.parse import urlsplit, urljoin
import json, re, sys, xml.etree.ElementTree as ET

root = Path("public")
origin = sys.argv[1].rstrip("/")
assert urlsplit(origin).scheme == "https"
pages = {"ro": (root/"index.html", "/"), "en": (root/"en/index.html", "/en/")}
music = {"ro": (root/"music/index.html", "/music/"), "en": (root/"en/music/index.html", "/en/music/")}
raw = {k:p.read_text(encoding="utf-8") for k,(p,u) in pages.items()}
verification = root/"google73a29a8ee3329290.html"
verification_before = verification.read_bytes()
assert verification_before
for p in (root/"robots.txt", root/"sitemap.xml"):
    print("Original", p.name, p.read_text(encoding="utf-8")[:1800])

def attrs(tag):
    return {m.group(1).lower():unescape(m.group(2) or m.group(3) or m.group(4) or "") for m in re.finditer(r'''([:\w-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))''',tag)}

def attr(tag, name):
    return attrs(tag).get(name, "")

def remove_tags(s, name, test):
    return re.sub(r"<"+name+r"\b[^>]*>",lambda m:"" if test(attrs(m.group(0))) else m.group(0),s,flags=re.I)

def in_head(s, markup):
    assert re.search(r"</head\s*>",s,re.I), "Missing head"
    return re.sub(r"</head\s*>",lambda m:markup+"\n"+m.group(),s,count=1,flags=re.I)

def ld(obj):
    return '<script type="application/ld+json">'+json.dumps(obj,ensure_ascii=False,separators=(",",":")).replace("<","\\u003c")+'</script>'

def existing_types(s):
    out=set()
    def walk(v):
        if isinstance(v,dict):
            t=v.get("@type",[])
            out.update([t] if isinstance(t,str) else [x for x in t if isinstance(x,str)] if isinstance(t,list) else [])
            for x in v.values(): walk(x)
        elif isinstance(v,list):
            for x in v: walk(x)
    for m in re.finditer(r"<script\b([^>]*)>(.*?)</script\s*>",s,re.I|re.S):
        if attr(m.group(1),"type").lower()=="application/ld+json":
            try: walk(json.loads(m.group(2)))
            except (ValueError,TypeError): print("Warning: pre-existing JSON-LD could not be parsed")
    return out

def metadata(s, lang, paths, title, description, new=False):
    own=origin+paths[lang][1]
    s=re.sub(r"<html\b[^>]*>",lambda m:re.sub(r'''\s+lang\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>]+)''',"",m.group(),flags=re.I)[:-1]+' lang="'+lang+'">',s,count=1,flags=re.I)
    s=remove_tags(s,"link",lambda a: "canonical" in a.get("rel","").lower().split() or ("alternate" in a.get("rel","").lower().split() and "hreflang" in a))
    managed={"og:url","og:locale","og:locale:alternate"}
    s=remove_tags(s,"meta",lambda a:a.get("name","").lower() in {"robots","googlebot"} or a.get("property","").lower() in managed)
    tags=['<link rel="canonical" href="'+escape(own,quote=True)+'">']
    for l in ("ro","en"):
        tags.append('<link rel="alternate" hreflang="'+l+'" href="'+escape(origin+paths[l][1],quote=True)+'">')
    tags.append('<link rel="alternate" hreflang="x-default" href="'+escape(origin+paths["ro"][1],quote=True)+'">')
    tags.append('<meta name="robots" content="index, follow, max-image-preview:large">')
    def has_meta(n):
        return any((attr(m.group(),"name") or attr(m.group(),"property")).lower()==n for m in re.finditer(r"<meta\b[^>]*>",s,re.I))
    if not re.search(r"<title\b[^>]*>.+?</title>",s,re.I|re.S):
        tags.append("<title>"+escape(title)+"</title>")
    if not has_meta("description"):
        tags.append('<meta name="description" content="'+escape(description,quote=True)+'">')
    if not has_meta("viewport"):
        tags.append('<meta name="viewport" content="width=device-width, initial-scale=1">')
    for key,value in {"og:title":title,"og:description":description,"og:type":"website","og:site_name":"WARP Digital King","og:url":own,"og:locale":"ro_RO" if lang=="ro" else "en_US","og:locale:alternate":"en_US" if lang=="ro" else "ro_RO"}.items():
        if not has_meta(key): tags.append('<meta property="'+key+'" content="'+escape(value,quote=True)+'">')
    if not has_meta("twitter:card"): tags.append('<meta name="twitter:card" content="summary">')
    return in_head(s,"\n".join(tags))

class Links(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True); self.links=[]; self.cur=None
    def handle_starttag(self,t,a):
        if t=="a":
            d=dict(a); self.cur=[d.get("href") or "",d.get("aria-label") or "",[]]
    def handle_data(self,d):
        if self.cur: self.cur[2].append(d)
    def handle_endtag(self,t):
        if t=="a" and self.cur:
            h,al,tx=self.cur; self.links.append((h," ".join(("".join(tx) or al).split()))); self.cur=None

platforms={"open.spotify.com":"Spotify","spotify.com":"Spotify","music.apple.com":"Apple Music","itunes.apple.com":"Apple Music","deezer.com":"Deezer","www.deezer.com":"Deezer","link.deezer.com":"Deezer","youtube.com":"YouTube","www.youtube.com":"YouTube","youtu.be":"YouTube","music.youtube.com":"YouTube Music","soundcloud.com":"SoundCloud","www.soundcloud.com":"SoundCloud","bandcamp.com":"Bandcamp","song.link":"Songlink","album.link":"Songlink","odesli.co":"Odesli","tidal.com":"TIDAL","listen.tidal.com":"TIDAL","music.amazon.com":"Amazon Music"}
catalog={}
for l,source in raw.items():
    parser=Links(); parser.feed(source)
    for h,label in parser.links:
        u=urlsplit(h)
        host=(u.hostname or "").lower()
        platform=platforms.get(host) or ("Bandcamp" if host.endswith(".bandcamp.com") else None)
        if u.scheme=="https" and platform and u.path.strip("/") and not u.username and not u.password:
            # Keep source URLs; strip only fragments for deduplication (video IDs may be query parameters).
            key=(host.removeprefix("www."),u.path.rstrip("/"),u.query)
            entry=catalog.setdefault(key,{"url":h,"platform":platform,"labels":{}})
            entry["labels"].setdefault(l,label)
print("Music source links:",len(catalog))

def accessible(s, lang):
    css="""<style id="warp-a11y">.warp-skip{position:fixed;left:1rem;top:1rem;transform:translateY(-200%);z-index:10000;background:#fff;color:#111;padding:.75rem 1rem;border-radius:.3rem}.warp-skip:focus{transform:none}a:focus-visible,button:focus-visible,input:focus-visible,select:focus-visible,textarea:focus-visible{outline:3px solid #e6bd52;outline-offset:3px}.warp-catalog-link{display:inline-block;margin:.35rem .5rem}</style>"""
    main=re.search(r"<main\b[^>]*>",s,re.I)
    target=attr(main.group(),"id") if main else ""
    if main and not target:
        target="warp-main"
        s=s[:main.end()-1]+' id="warp-main"'+s[main.end()-1:]
    if not main:
        h=re.search(r"<h1\b[^>]*>",s,re.I)
        if h:
            target=attr(h.group(),"id") or "warp-main"
            if not attr(h.group(),"id"): s=s[:h.end()-1]+' id="warp-main"'+s[h.end()-1:]
    if target and "warp-skip" not in s:
        skip='<a class="warp-skip" href="#'+escape(target,quote=True)+'">'+("Sari la conținut" if lang=="ro" else "Skip to content")+'</a>'
        s=re.sub(r"<body\b[^>]*>",lambda m:m.group()+skip,s,count=1,flags=re.I)
    # A native focus target, only when we added the ID.
    s=re.sub(r'(<(?:main|h1)\b[^>]*\bid="warp-main")([^>]*>)',lambda m:m.group(0) if "tabindex=" in m.group(0).lower() else m.group(1)+' tabindex="-1"'+m.group(2),s,count=1,flags=re.I)
    return in_head(s,css)

titles={"ro":"WARP Digital King – Artist și muzică electronică","en":"WARP Digital King – Electronic Music Artist"}
desc={"ro":"Site-ul WARP Digital King: muzică electronică, albume, videoclipuri și linkuri către platformele muzicale.","en":"WARP Digital King: electronic music, releases, music videos and links to music platforms."}
for l,(p,u) in pages.items():
    s=metadata(raw[l],l,pages,titles[l],desc[l])
    types=existing_types(s)
    graph=[]
    if l=="ro" and "WebSite" not in types:
        graph.append({"@type":"WebSite","@id":origin+"/#website","url":origin+"/","name":"WARP Digital King","inLanguage":["ro","en"]})
    if not types.intersection({"WebPage","ProfilePage","CollectionPage"}):
        graph.append({"@type":"WebPage","url":origin+u,"name":titles[l],"inLanguage":l,"about":{"@type":"Person","name":"WARP Digital King"}})
    if graph: s=in_head(s,ld({"@context":"https://schema.org","@graph":graph}))
    destination=music[l][1]
    if not re.search(r'''href\s*=\s*["'](?:'''+re.escape(origin)+r''')?'''+re.escape(destination)+r'''["']''',s,re.I):
        link='<a class="warp-catalog-link" href="'+destination+'">'+("Catalog muzical" if l=="ro" else "Music catalog")+'</a>'
        if re.search(r"</nav\s*>",s,re.I):
            s=re.sub(r"</nav\s*>",lambda m:link+m.group(),s,count=1,flags=re.I)
        else:
            s=re.sub(r"</body\s*>",lambda m:'<p>'+link+'</p>'+m.group(),s,count=1,flags=re.I)
    s=accessible(s,l)
    p.write_text(s,encoding="utf-8")

catalog_css="""<style>html{color-scheme:dark}*{box-sizing:border-box}body{margin:0;background:#101014;color:#f5f2eb;font:1rem/1.65 system-ui,-apple-system,sans-serif}header,main,footer{max-width:70rem;margin:auto;padding:1.3rem clamp(1rem,4vw,3rem)}header{display:flex;flex-wrap:wrap;justify-content:space-between;align-items:center;gap:1rem;border-bottom:1px solid #39343a}nav{display:flex;flex-wrap:wrap;gap:1rem}a{color:#f3cf75;text-underline-offset:.2em}a:focus-visible{outline:3px solid #f3cf75;outline-offset:4px}h1,h2{line-height:1.2;color:#fff}h1{font-size:clamp(2rem,6vw,3.8rem);margin:.65em 0 .4em}p{max-width:66ch}ul{list-style:none;padding:0;display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,16rem),1fr));gap:.8rem}li{padding:1rem;border:1px solid #514b43;border-radius:.7rem;background:#1b1a20;overflow-wrap:anywhere}li a{display:block;font-weight:650}small{color:#d8d1c5}footer{border-top:1px solid #39343a}.brand{font-weight:750;letter-spacing:.08em;text-decoration:none}.eyebrow{letter-spacing:.12em;color:#e8c46d;font-size:.85rem;text-transform:uppercase}</style>"""
for l,(p,u) in music.items():
    ro=l=="ro"
    other="en" if ro else "ro"
    title="Catalog muzical | WARP Digital King" if ro else "Music catalog | WARP Digital King"
    description="Descoperă muzica WARP Digital King și linkurile muzicale publicate pe site-ul oficial." if ro else "Discover WARP Digital King's music and the music links published on the official website."
    items=[]
    for entry in catalog.values():
        platform=entry["platform"]
        label=entry["labels"].get(l) or entry["labels"].get(other) or platform
        label=label.strip()[:160] or platform
        items.append('<li><a href="'+escape(entry["url"],quote=True)+'">'+escape(label)+'</a><small>'+escape(platform)+'</small></li>')
    listing="<ul>"+ "".join(items)+"</ul>" if items else '<p>'+("Linkurile către lansări vor fi adăugate pe măsură ce sunt confirmate." if ro else "Release links will be added when confirmed.")+'</p>'
    main_title="Catalog muzical" if ro else "Music catalog"
    intro="Explorează muzica electronică, albumele și videoclipurile WARP Digital King. Linkurile de mai jos provin din paginile existente ale site-ului." if ro else "Explore WARP Digital King's electronic music, releases and music videos. The links below come from the existing website pages."
    nav_home="Acasă" if ro else "Home"
    link_title="Ascultă și descoperă" if ro else "Listen and discover"
    note="Disponibilitatea lansărilor și statisticile sunt stabilite de platformele muzicale." if ro else "Release availability and statistics are determined by the music platforms."
    s='<!doctype html><html lang="'+l+'"><head><meta charset="utf-8"><title>'+escape(title)+'</title>'+catalog_css+'</head><body><header><a class="brand" href="'+pages[l][1]+'">WARP DIGITAL KING</a><nav aria-label="'+("Navigare" if ro else "Navigation")+'"><a href="'+pages[l][1]+'">'+nav_home+'</a><a href="'+music[other][1]+'" hreflang="'+other+'" lang="'+other+'">'+("English" if ro else "Română")+'</a></nav></header><main><p class="eyebrow">WARP DIGITAL KING / 2027</p><h1>'+main_title+'</h1><p>'+intro+'</p><h2>'+link_title+'</h2>'+listing+'<p><small>'+note+'</small></p></main><footer><a href="'+pages[l][1]+'">'+("Site oficial" if ro else "Official website")+'</a></footer></body></html>'
    s=metadata(s,l,music,title,description,True)
    s=in_head(s,ld({"@context":"https://schema.org","@type":"CollectionPage","url":origin+u,"name":title,"description":description,"inLanguage":l,"about":{"@type":"Person","name":"WARP Digital King"}}))
    s=accessible(s,l)
    p.parent.mkdir(parents=True,exist_ok=True)
    p.write_text(s,encoding="utf-8")


# TikTok catalog: historical identified titles and official profile embed.
tt={"ro":(root/"tiktok/index.html","/tiktok/"),"en":(root/"en/tiktok/index.html","/en/tiktok/")}
profile="https://www.tiktok.com/@digital.king59"
# Titles previously identified from the artist's posts or supplied by the artist.
# No fabricated video IDs or assumption that each title has a distinct current live post.
known_titles=["Secret Above the Clouds","Digital Empire","Sky Reverse","The Sound","Above the Clouds Remix","Beyond Impossible","Slow Motion Love","Christmas Is Coming","LAMBA — Electronic Chill Remix","Dans Dabke","Cerul albastru (varianta 2)","WARNING!!! DJ PLAYING TONIGHT","Hipnotic","WARP – Since 2050, Made in Saturn"]
known_titles=list(dict.fromkeys(known_titles))
known_links=["https://vm.tiktok.com/ZN8VxMyGe/","https://vm.tiktok.com/ZN8qFR2Mw/"]
for l,(p,u) in tt.items():
    ro=l=="ro"; other="en" if ro else "ro"
    title=("Catalog TikTok | " if ro else "TikTok catalog | ")+"WARP Digital King"
    description=("Descoperă muzica și videoclipurile WARP Digital King pe TikTok, profilul oficial și o arhivă parțială a titlurilor identificate." if ro else "Discover WARP Digital King on TikTok, the official profile and a partial archive of previously identified titles.")
    label="Catalog TikTok" if ro else "TikTok catalog"
    intro="Muzică și videoclipuri de pe profilul @digital.king59." if ro else "Music and videos from @digital.king59."
    note="Arhivă parțială: titluri identificate anterior, nu o listă verificată integral a postărilor actuale. Titlurile originale sunt păstrate; linkurile individuale lipsă nu sunt inventate." if ro else "Partial archive: previously identified titles, not a fully verified list of current posts. Original titles are preserved; missing individual links are not invented."
    embednote="Încarcă profilul TikTok pentru a vedea până la 10 videoclipuri recente, în funcție de disponibilitate. Aceasta conectează browserul la TikTok." if ro else "Load the TikTok profile to see up to 10 recent videos, subject to availability. This connects your browser to TikTok."
    load="Încarcă profilul TikTok" if ro else "Load TikTok profile"
    search="Caută în catalog" if ro else "Search catalog"
    heading="Titluri identificate anterior" if ro else "Previously identified titles"
    linkheading="Linkuri video furnizate de artist" if ro else "Video links supplied by the artist"
    cards="".join('<li>'+escape(t)+'</li>' for t in known_titles)
    links="".join('<li><a href="'+escape(h,quote=True)+'">'+("Deschide videoclipul " if ro else "Open video ")+str(i+1)+'</a></li>' for i,h in enumerate(known_links))
    embed='<blockquote class="tiktok-embed" cite="'+profile+'" data-unique-id="digital.king59" data-embed-type="creator" style="max-width:720px;width:100%;margin:1rem 0"><section><a href="'+profile+'">@digital.king59</a></section></blockquote>'
    js="""<script>
(function(){
const q=document.getElementById('tt-search'), rows=Array.from(document.querySelectorAll('#tt-titles li')), count=document.getElementById('tt-count');
q.addEventListener('input',function(){const term=q.value.trim().toLocaleLowerCase();let n=0;rows.forEach(function(r){r.hidden=!r.textContent.toLocaleLowerCase().includes(term);if(!r.hidden)n++;});count.textContent=n+' / '+rows.length;});
const b=document.getElementById('tt-load');b.addEventListener('click',function(){if(document.getElementById('tt-script'))return;document.getElementById('tt-embed').hidden=false;const s=document.createElement('script');s.id='tt-script';s.async=true;s.src='https://www.tiktok.com/embed.js';document.head.appendChild(s);b.disabled=true;});
})();
</script>"""
    extra_css='<style>[hidden]{display:none!important}input,button{font:inherit;padding:.65rem .85rem;border:1px solid #a68d58;border-radius:.35rem;background:#1b1a20;color:#fff;max-width:100%}button{cursor:pointer}button:disabled{opacity:.7}.tt-profile{display:inline-block;margin:.6rem 0}.tt-count{margin-left:.5rem}</style>'
    s='<!doctype html><html lang="'+l+'"><head><meta charset="utf-8"><title>'+escape(title)+'</title>'+catalog_css+extra_css+'</head><body><header><a class="brand" href="'+pages[l][1]+'">WARP DIGITAL KING</a><nav aria-label="'+("Navigare" if ro else "Navigation")+'"><a href="'+pages[l][1]+'">'+("Acasă" if ro else "Home")+'</a><a href="'+music[l][1]+'">'+("Muzică" if ro else "Music")+'</a><a href="'+tt[other][1]+'" hreflang="'+other+'" lang="'+other+'">'+("English" if ro else "Română")+'</a></nav></header><main><p class="eyebrow">WARP DIGITAL KING / 2027</p><h1>'+label+'</h1><p>'+intro+'</p><a class="tt-profile" href="'+profile+'">'+("Vezi toate postările pe TikTok" if ro else "View all posts on TikTok")+' · @digital.king59</a><h2>'+("Videoclipuri recente" if ro else "Recent videos")+'</h2><p>'+embednote+'</p><button id="tt-load" type="button">'+load+'</button><div id="tt-embed" hidden>'+embed+'</div><h2>'+heading+'</h2><p>'+note+'</p><label for="tt-search">'+search+'</label> <input type="search" id="tt-search"><span class="tt-count" id="tt-count" aria-live="polite">'+str(len(known_titles))+' / '+str(len(known_titles))+'</span><ul id="tt-titles">'+cards+'</ul><h2>'+linkheading+'</h2><ul>'+links+'</ul></main><footer><a href="'+pages[l][1]+'">'+("Site oficial" if ro else "Official website")+'</a></footer>'+js+'</body></html>'
    s=metadata(s,l,tt,title,description,True)
    s=in_head(s,ld({"@context":"https://schema.org","@type":"CollectionPage","url":origin+u,"name":title,"description":description,"inLanguage":l,"about":{"@type":"Person","name":"WARP Digital King","sameAs":[profile]}}))
    s=accessible(s,l)
    p.parent.mkdir(parents=True,exist_ok=True)
    p.write_text(s,encoding="utf-8")
    for base,_ in (pages[l],music[l]):
        h=base.read_text(encoding="utf-8")
        link='<a class="warp-catalog-link" href="'+u+'">'+label+'</a>'
        if 'href="'+u+'"' not in h:
            if re.search(r"</nav\s*>",h,re.I): h=re.sub(r"</nav\s*>",lambda m:link+m.group(),h,count=1,flags=re.I)
            else: h=re.sub(r"</body\s*>",lambda m:'<p>'+link+'</p>'+m.group(),h,count=1,flags=re.I)
            base.write_text(h,encoding="utf-8")
print("TikTok catalog:",len(known_titles),"historically identified titles;",len(known_links),"artist supplied video links; full profile linked")


# WARP EPK 2027: verified portfolio links and bilingual booking pages.
epk={"ro":(root/"press/index.html","/press/"),"en":(root/"en/press/index.html","/en/press/")}
official_links=[
("ONE — Spotify","https://open.spotify.com/album/2FQchjhEADDu1rH8qK7FZH"),
("THE SOUND — Spotify","https://open.spotify.com/album/5JiLuTv8EyujaSZdTK5Fjv"),
("Wired AI Radio","https://wiredairadio.com/artist/3b2d1499-fb0c-4124-9c24-db004c1a1bfc"),
("TikTok — @digital.king59","https://www.tiktok.com/@digital.king59"),
("YouTube — WARPDigitalKing","https://www.youtube.com/@WARPDigitalKing")]
for l,(p,u) in epk.items():
    ro=l=="ro"; other="en" if ro else "ro"
    label="Presă și booking" if ro else "Press & booking"
    title=label+" | WARP Digital King"
    description=("Portofoliu artistic, albume, radio și contact pentru evenimente." if ro else "Artist portfolio, releases, radio and event booking contact.")
    bio=("WARP Digital King este proiectul muzical independent al lui Adrian Gheorghe din București, România. Proiectul explorează muzica electronică, dance, bass și sound design experimental, cu muzică și videoclipuri realizate cu ajutorul AI." if ro else "WARP Digital King is the independent music project of Adrian Gheorghe from Bucharest, Romania, exploring electronic music, dance, bass and experimental sound design through AI-assisted music and video production.")
    status=("Wired AI Radio a confirmat prin email intrarea în rotație a cinci melodii. HotHits a confirmat includerea a două videoclipuri în coada de difuzare; difuzarea efectivă nu este confirmată. AXENMAG a aprobat o recenzie pentru ONE, încă nepublicată la data de 31 decembrie 2026." if ro else "Wired AI Radio confirmed five tracks in rotation by email. HotHits confirmed two music videos were queued; actual airplay is not confirmed. AXENMAG approved a review of ONE, not yet verified as published as of 31 December 2026.")
    show=("Concept scenic propus: set electronic de 45–60 minute, cu selecție de piese și elemente vizuale futuriste. Formatul, disponibilitatea și cerințele tehnice se stabilesc cu organizatorul. Nu sunt anunțate concerte confirmate." if ro else "Proposed live concept: a 45–60 minute electronic set with selected tracks and futuristic visuals. Format, availability and technical requirements are subject to discussion with the organizer. No confirmed shows are announced.")
    listing="<ul>"+"".join('<li><a href="'+escape(h,quote=True)+'">'+escape(t)+'</a></li>' for t,h in official_links)+"</ul>"
    nav='<nav aria-label="'+("Navigare" if ro else "Navigation")+'"><a href="'+pages[l][1]+'">'+("Acasă" if ro else "Home")+'</a><a href="'+music[l][1]+'">'+("Muzică" if ro else "Music")+'</a><a href="'+epk[other][1]+'" hreflang="'+other+'" lang="'+other+'">'+("English" if ro else "Română")+'</a></nav>'
    h='<!doctype html><html lang="'+l+'"><head><meta charset="utf-8"><title>'+escape(title)+'</title>'+catalog_css+'</head><body><header><a class="brand" href="'+pages[l][1]+'">WARP DIGITAL KING</a>'+nav+'</header><main><p class="eyebrow">ELECTRONIC PRESS KIT / 2027</p><h1>'+label+'</h1><p>'+bio+'</p><h2>'+("Portofoliu" if ro else "Portfolio")+'</h2>'+listing+'<h2>'+("Radio și presă" if ro else "Radio and press")+'</h2><p>'+status+'</p><h2>'+("Concept de spectacol" if ro else "Proposed live show")+'</h2><p>'+show+'</p><h2>Booking</h2><p>'+("Pentru concerte, festivaluri, cluburi și evenimente, contact:" if ro else "For concerts, festivals, clubs and events, contact:")+' <a href="mailto:warpdigitalking@gmail.com">warpdigitalking@gmail.com</a></p></main><footer><a href="'+pages[l][1]+'">'+("Site oficial" if ro else "Official website")+'</a></footer></body></html>'
    h=metadata(h,l,epk,title,description,True)
    h=in_head(h,ld({"@context":"https://schema.org","@type":"WebPage","url":origin+u,"name":title,"inLanguage":l,"about":{"@type":"Person","name":"WARP Digital King","sameAs":[official_links[2][1],official_links[3][1],official_links[4][1]]}}))
    h=accessible(h,l)
    p.parent.mkdir(parents=True,exist_ok=True); p.write_text(h,encoding="utf-8")
    for base,_ in (pages[l],music[l],tt[l]):
        h=base.read_text(encoding="utf-8")
        if 'href="'+u+'"' not in h:
            link='<a class="warp-catalog-link" href="'+u+'">'+label+'</a>'
            if re.search(r"</nav\s*>",h,re.I): h=re.sub(r"</nav\s*>",lambda m:link+m.group(),h,count=1,flags=re.I)
            else: h=re.sub(r"</body\s*>",lambda m:'<p>'+link+'</p>'+m.group(),h,count=1,flags=re.I)
        # Add direct links only when absent; preserve the existing design.
        if base==music[l][0]:
            missing=[(t,url) for t,url in official_links[:3] if url not in h]
            if missing:
                section='<section><h2>'+("Albume și radio" if ro else "Albums and radio")+'</h2><ul>'+"".join('<li><a href="'+escape(url,quote=True)+'">'+escape(t)+'</a></li>' for t,url in missing)+'</ul></section>'
                h=re.sub(r"</main\s*>",lambda m:section+m.group(),h,count=1,flags=re.I)
        base.write_text(h,encoding="utf-8")
print("EPK: RO/EN, direct album and radio links, booking concept and contact")


# WARP BRAND IDENTITY V1.3: one stable artist identity across all languages.
artist_id=origin+"/#artist"
website_id=origin+"/#website"
identity_urls=[
    "https://www.youtube.com/channel/UCxbOiccsqwnsT2qlZjlJ9uw",
    "https://www.tiktok.com/@digital.king59",
    "https://wiredairadio.com/artist/3b2d1499-fb0c-4124-9c24-db004c1a1bfc"]
album_urls=[
    ("ONE","https://open.spotify.com/album/2FQchjhEADDu1rH8qK7FZH"),
    ("THE SOUND","https://open.spotify.com/album/5JiLuTv8EyujaSZdTK5Fjv")]
identity_types={"Person","WebSite","WebPage","ProfilePage","CollectionPage"}
def prune_identity(obj):
    # Replace old site/artist/page nodes; preserve unrelated structured data.
    if isinstance(obj,list):
        return [v for x in obj if (v:=prune_identity(x)) is not None]
    if not isinstance(obj,dict): return obj
    ts=obj.get("@type",[])
    ts=[ts] if isinstance(ts,str) else ts
    if isinstance(ts,list) and any(t in identity_types for t in ts): return None
    if "@graph" in obj:
        graph=prune_identity(obj["@graph"])
        if not graph and set(obj)<= {"@context","@graph"}: return None
        return dict(obj,**{"@graph":graph})
    return obj

def replace_identity_script(m):
    if attr(m.group(1),"type").lower()!="application/ld+json": return m.group(0)
    try: obj=json.loads(m.group(2))
    except ValueError:
        print("Warning: retaining unparseable pre-existing JSON-LD")
        return m.group(0)
    kept=prune_identity(obj)
    return ld(kept) if kept else ""

def replace_meta(h, key, value, prop=False):
    a="property" if prop else "name"
    h=remove_tags(h,"meta",lambda x:x.get(a,"").lower()==key)
    return in_head(h,'<meta '+a+'="'+key+'" content="'+escape(value,quote=True)+'">')

for group in (pages,music,tt,epk):
    for l,(p,u) in group.items():
        ro=l=="ro"; own=origin+u
        h=p.read_text(encoding="utf-8")
        artist_description=("WARP Digital King este numele artistic al lui Adrian Gheorghe, creator independent de muzică electronică, EDM și producții audiovizuale asistate de AI, din București, România." if ro else "WARP Digital King is the artistic name of Adrian Gheorghe, an independent electronic music and EDM creator from Bucharest, Romania, working with AI-assisted audiovisual production.")
        if group is pages:
            title=("WARP Digital King | Adrian Gheorghe – artist de muzică electronică" if ro else "WARP Digital King | Adrian Gheorghe – Electronic Music Artist")
            page_description=artist_description
            h=re.sub(r"<title\b[^>]*>.*?</title\s*>",lambda m:"<title>"+escape(title)+"</title>",h,count=1,flags=re.I|re.S)
        else:
            title=unescape(re.search(r"<title\b[^>]*>(.*?)</title\s*>",h,re.I|re.S).group(1))
            page_description=next((attr(m.group(),"content") for m in re.finditer(r"<meta\b[^>]*>",h,re.I) if attr(m.group(),"name").lower()=="description"),artist_description)
        for k,v,prop in [("description",page_description,False),("og:site_name","WARP Digital King",True),("og:title",title,True),("og:description",page_description,True),("twitter:title",title,False),("twitter:description",page_description,False)]:
            h=replace_meta(h,k,v,prop)
        # Keep visible identity and direct links consistent with structured data.
        if group is pages:
            parser=Links(); parser.feed(h)
            existing={link.rstrip("/") for link,label in parser.links}
            candidates=[("YouTube","https://www.youtube.com/channel/UCxbOiccsqwnsT2qlZjlJ9uw"),("TikTok",identity_urls[1]),("Wired AI Radio",identity_urls[2])]+[(name+" – Spotify",link) for name,link in album_urls]
            if any(x.lower().rstrip("/")=="https://www.youtube.com/@warpdigitalking" for x in existing):
                candidates=[(n,v) for n,v in candidates if n!="YouTube"]
            missing=[(n,v) for n,v in candidates if v.rstrip("/") not in existing]
            items=" · ".join('<a href="'+escape(v,quote=True)+'">'+escape(n)+'</a>' for n,v in missing)
            block='<section id="warp-artist-identity" aria-label="'+("Identitate artistică" if ro else "Artist identity")+'" style="max-width:70rem;margin:1.5rem auto;padding:0 1rem"><h2>WARP Digital King – Adrian Gheorghe</h2><p>'+escape(artist_description)+'</p>'
            if items: block+="<p>"+items+"</p>"
            block+='</section>'
            if not re.search(r'id=["\']warp-artist-identity["\']',h):
                if re.search(r"</main\s*>",h,re.I): h=re.sub(r"</main\s*>",lambda m:block+m.group(),h,count=1,flags=re.I)
                else: h=re.sub(r"</body\s*>",lambda m:block+m.group(),h,count=1,flags=re.I)
            # Update obsolete album description from the original homepage.
            h=h.replace("Linkul individual al albumului va fi adăugat după confirmare.","Linkul albumului este disponibil în catalogul muzical.").replace("A dedicated album link will be added once confirmed.","The album link is available in the music catalog.")
        h=re.sub(r"<script\b([^>]*)>(.*?)</script\s*>",replace_identity_script,h,flags=re.I|re.S)
        person={"@type":"Person","@id":artist_id,"name":"WARP Digital King","alternateName":["Adrian Gheorghe","@WarpDigitalKing","@digital.king59"],"url":origin+"/","description":artist_description,"sameAs":identity_urls}
        website={"@type":"WebSite","@id":website_id,"name":"WARP Digital King","url":origin+"/","inLanguage":["ro","en"],"publisher":{"@id":artist_id}}
        page={"@type":"CollectionPage" if group in (music,tt) else "WebPage","@id":own+"#webpage","url":own,"name":title,"description":page_description,"inLanguage":l,"isPartOf":{"@id":website_id},"about":{"@id":artist_id}}
        if group is pages or group is epk:
            page["mainEntity"]={"@id":artist_id}
        graph=[person,website,page]
        # Albums are releases, not sameAs identity profiles.
        if group is music or group is epk:
            for name,link in album_urls:
                graph.append({"@type":"MusicAlbum","@id":link,"name":name,"url":link,"byArtist":{"@id":artist_id}})
            page["mentions"]=[{"@id":link} for name,link in album_urls]
        payload={"@context":"https://schema.org","@graph":graph}
        h=in_head(h,ld(payload))
        assert json.loads(json.dumps(payload))==payload
        assert artist_id in h and website_id in h
        assert len([m for m in re.finditer(r"<meta\b[^>]*>",h,re.I) if attr(m.group(),"property")=="og:site_name"])==1
        p.write_text(h,encoding="utf-8")
        print("BRAND IDENTITY PASS",u,"stable Person + WebSite IDs, social links, localized metadata")
print("WARP BRAND IDENTITY V1.3: eight pages, three identity profiles, two release links")

# Retain valid existing sitemap destinations, with one entry per canonical path.
ns="http://www.sitemaps.org/schemas/sitemap/0.9"
ET.register_namespace("",ns)
sitemap=root/"sitemap.xml"
old=ET.parse(sitemap)
assert old.getroot().tag in ("{"+ns+"}urlset","urlset"), "Unexpected sitemap format"
urls={}
for node in old.getroot():
    loc=next((x for x in node if x.tag.rsplit("}",1)[-1]=="loc"),None)
    if loc is None or not loc.text: continue
    parsed=urlsplit(loc.text.strip())
    if parsed.scheme!="https" or parsed.netloc!=urlsplit(origin).netloc or parsed.query or parsed.fragment: continue
    path=parsed.path or "/"
    dest=root/path.lstrip("/")
    if dest.is_dir(): path=path.rstrip("/")+"/"; dest=dest/"index.html"
    if dest.is_file() and dest.resolve().is_relative_to(root.resolve()) and dest.suffix==".html":
        if path.endswith("/index.html"): path=path[:-10]
        urls[origin+path]=True
for p,u in list(pages.values())+list(music.values())+list(tt.values())+list(epk.values()): urls[origin+u]=True
tree=ET.Element("{"+ns+"}urlset")
for url in sorted(urls):
    e=ET.SubElement(tree,"{"+ns+"}url"); ET.SubElement(e,"{"+ns+"}loc").text=url
ET.ElementTree(tree).write(sitemap,encoding="utf-8",xml_declaration=True)
(root/"robots.txt").write_text("User-agent: *\nAllow: /\nSitemap: "+origin+"/sitemap.xml\n",encoding="utf-8")
assert verification.read_bytes()==verification_before
assert len(ET.parse(sitemap).getroot())==len(urls)
for l,(p,u) in list(pages.items())+list(music.items())+list(tt.items())+list(epk.items()):
    h=p.read_text(encoding="utf-8")
    links=[attrs(m.group()) for m in re.finditer(r"<link\b[^>]*>",h,re.I)]
    canonical=[a.get("href") for a in links if "canonical" in a.get("rel","").lower().split()]
    assert canonical==[origin+u], (p,canonical)
    assert {a.get("hreflang") for a in links if a.get("hreflang")} >= {"ro","en","x-default"}
    assert origin+u in urls
    assert re.search(r"<html\b[^>]*\blang=\""+l+r"\"",h,re.I)
    print("SEO PASS",u,"canonical, language, hreflang, sitemap; bytes",p.stat().st_size)
print("SEO PASS robots.txt, sitemap:",len(urls),"unique URLs; Google verification unchanged")
PY
