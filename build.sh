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


# WARP PHILOSOPHY / DIAMONDS OF WISDOM, bilingual reading edition.
python3 - "$origin" <<'WARP_WISDOM_PY'
from pathlib import Path
from html import escape
import json, re, sys, xml.etree.ElementTree as ET
root=Path("public")
origin=sys.argv[1].rstrip("/")
sections=json.loads(r'''[{"ro":"Dualismul Latent","en":"Latent Dualism","items":[["În spatele unui om slab este un om puternic.","Behind a weak person stands a strong person."],["În spatele unui om bun se poate afla un om rău.","Behind a good person there may be an evil person."],["În spatele unui om fără curaj se află un om curajos.","Behind a person without courage stands a courageous person."]]},{"ro":"Proverbe 2","en":"Proverbs 2","items":[["Nu pierde timpul să iei bărbatul altei femei, ci mai degrabă caută-l pe al tău.","Do not waste your time trying to take another woman's man; rather, look for your own."],["Pentru cei proavort: Ți-ar fi plăcut ca părinții tăi să te avorteze pe tine?","For those who support abortion: Would you have liked your parents to have aborted you?"],["Nu disprețui pe nimeni, oricât de mic sau slab ar fi, pentru că Dumnezeu exact prin el îți va da o lecție pe care să nu o uiți niciodată.","Do not despise anyone, no matter how insignificant or weak they may seem, because God may teach you an unforgettable lesson through that very person."],["Bunătatea și răutatea sunt contagioase, așa că fii bucuros sau precaut de cine te apropii.","Kindness and wickedness are contagious, so be glad or cautious about whom you approach."],["Dumnezeu către un ateu: Eu am fost, sunt și voi fi aici mereu; tu unde ești?","God to an atheist: I was, I am, and I will always be here; where are you?"],["În viață este bine să te oprești din când în când și să te uiți la tine, dacă te afli într-o situație bună sau rea sau dacă trebuie să schimbi ceva la tine.","In life, it is good to stop from time to time and look at yourself, to see whether you are in a good or bad situation and whether you need to change something about yourself."],["Unii oameni simpli ar vrea să fie ca cei celebri și cei celebri ar vrea să fie ca cei simpli, așa că fiecare ar fi bine să se gândească la ceea ce vrea.","Some ordinary people wish to be famous, and famous people wish to be ordinary, so everyone should think about what they truly want."],["De Dumnezeu și de iubire nu vă veți sătura niciodată.","You will never have your fill of God and love."],["În viață balansul (dreapta socoteală în toate) este totul.","In life, balance — sound judgment in all things — is everything."],["Dacă ai ceva prea mult pentru tine, bunătate, inteligență, iubire, bogăție, dă și altora.","If you have more than you need of anything — kindness, intelligence, love or wealth — share it with others."],["În situații de pericol sau dacă se întâmplă ceva, toți se mobilizează colectiv și uită diferențele între ei și se ajută între ei.","In times of danger or crisis, people mobilize together, forget their differences and help one another."],["De ce se întâlnesc oameni buni cu cei răi câteodată? (Preotul Gheorghe Burlănescu.) Ca cei buni să-i ardă pe cei răi cu bunătatea lor, să-i pătrundă până la suflet și să vadă și ei că nu există doar oameni răi în lume; dacă au avut parte doar de rău în viață, să fie ca un șoc pentru ei și să se trezească din întunericul în care se află.","Why do good people sometimes meet bad people? (Father Gheorghe Burlănescu.) So that the good may burn the wicked with their kindness, reaching their very souls and showing them that not everyone in the world is bad; if they have known only evil, it may shock them awake from their darkness."],["Unii japonezi sau în alte culturi zic: Aceștia sunt generația pierdută, dar aceștia sunt salvarea acelui popor de fapt.","Some people in Japan or other cultures say, “This is the lost generation,” yet in fact it is that generation that may save their people."],["Dacă Dumnezeu iartă greșelile oamenilor, de ce nu-ți pot ierta și ei greșelile tale?","If God forgives people's mistakes, why can they not forgive yours?"],["Iubirea este din rai, poate de aceea este așa plăcută și frumoasă.","Love comes from paradise; perhaps that is why it is so delightful and beautiful."],["Să te căsătorești doar cu persoana pe care o iubești, altfel pot apărea probleme.","Marry only the person you love; otherwise, problems may arise."]]},{"ro":"Proverbe 3","en":"Proverbs 3","items":[["La unii oameni, buni sau răi, le este frică de Adevăr sau să afle adevărul.","Some people, good or bad, fear the Truth or fear discovering it."],["Vezi că frumusețea nu ține pentru totdeauna și te poți trezi la 50, 60 de ani cu bani, cu cariera realizată, dar greu te mai iubește cineva cu adevărat la vârsta aceea.","Remember that beauty does not last forever; you may find yourself at fifty or sixty with money and a successful career, yet struggle to find someone who truly loves you at that age."],["Ești frumoasă sau frumos? Dăruiește-ți frumusețea doar persoanei pe care o iubești pentru totdeauna.","Are you beautiful or handsome? Give your beauty only to the person you love forever."],["Pentru fetele care poartă haine care să te răpească cu frumusețea lor: dacă ele fac asta, cum sunt de fapt ca persoană nu va ști nimeni.","For girls who wear clothes intended to captivate others with their beauty: if they do that, no one will know who they truly are as people."],["Sau poți fi foarte frumoasă, dar dacă ești o persoană acră ca o murătură (sau ești ca o scorpie), cine te vrea atunci?","You may be very beautiful, but if you are as sour as a pickle (or as mean as a shrew), who will want you then?"],["Totuși orice om, oricât de rău ar fi, se poate schimba dacă cineva îi arată iubire totală.","Yet anyone, no matter how mean, can change if someone shows them complete love."],["Persoanele geloase și foarte geloase sunt fricoase: își iubesc partenerul sau soțul extrem de mult și le e frică că oricine le poate fura iubirea; de aceea, dacă iubești o persoană geloasă, dă-i toată dragostea ta mereu când vrea și gelozia se va mai calma sau va dispărea temporar sau permanent.","Jealous and very jealous people are fearful: they love their partner or spouse immensely and fear that anyone might steal their love. Therefore, if you love a jealous person, give them your love whenever they need it, and their jealousy may subside or disappear, temporarily or permanently."],["Faima și banii te mulțumesc o vreme, dar dragostea adevărată te mulțumește pentru totdeauna.","Fame and money satisfy you for a while, but true love satisfies you forever."],["Aproape toți oamenii au daruri de la Dumnezeu, unii mai puține, alții mai multe. Poate ar fi bine să afli și care este darul tău.","Almost everyone has gifts from God, some fewer and others more. Perhaps you should discover your own gift."],["E bine să fii onest cu Dumnezeu, El apreciază asta.","It is good to be honest with God; He appreciates it."],["Nu încerca să-L păcălești pe Dumnezeu, astfel îți va zăpăci mințile și o să începi să minți.","Do not try to deceive God, lest your mind become confused and you begin to lie."],["Cere lucruri bune și Dumnezeu ți le va da.","Ask for good things and God will give them to you."],["Eu (Adrian) tot om ca voi sunt.","I (Adrian) am human, just like you."],["Bunătatea exagerată se pare că este demonul meu, dar îmi pune Dumnezeu frână când crede El de cuviință.","Excessive kindness seems to be my demon, but God restrains me whenever He sees fit."],["Oamenii singuri, fără iubire, devin duri, triști, nu mai simt nimic, câteodată chiar răi.","Lonely people without love become hard, sad, numb, and sometimes even cruel."],["Dumnezeu: Crezi că există ceva ce Eu nu pot să fac?","God: Do you think there is anything I cannot do?"],["Cere și ți se va da, dar să fie un lucru bun.","Ask and it shall be given to you, but let it be something good."]]},{"ro":"Proverbe 4","en":"Proverbs 4","items":[["Cum poți să ignori iubirea? (Pentru cei îndrăgostiți.)","How can you ignore love? (For those in love.)"],["De ce să îți oferi frumusețea (goliciunea trupului) tuturor și toți să te trateze ca un obiect sexual cu care și-ar trata nevoile sexuale, când poți să te îmbraci decent și să îți oferi inima doar celui care te iubește și să faci dragoste cu el când sunteți unul al celuilalt?","Why offer your beauty (your naked body) to everyone and be treated as an object for sexual gratification, when you can dress modestly, give your heart only to the one who loves you, and make love when you belong to each other?"],["Nu o să te cunoască nimeni cine ești ca persoană și ce poți să faci dacă umbli aproape goală pe stradă.","No one will discover who you are as a person or what you can do if you walk almost naked in the street."],["Sau ce ar zice femeile dacă toți bărbații ar umbla doar în chiloți mulați pe stradă mereu? Nu s-ar simți cam prost lângă ei? Nu s-ar simți tensionate sexual lângă ei?","What would women say if all men walked the streets in tight underwear all the time? Would they not feel uncomfortable around them? Would they not feel sexually tense around them?"],["Femeile trebuie tratate cu respect, nu privite ca niște jucării sexuale.","Women should be treated with respect, not regarded as sex toys."],["De ce să înnebunești sute sau mii de bărbați pe TikTok sau Facebook stând aproape goală, când poți să găsești un bărbat să fie al tău și să-i dai doar lui toată frumusețea ta, fiindcă te iubește?","Why drive hundreds or thousands of men wild on TikTok or Facebook by appearing almost naked, when you could find a man of your own and give your beauty only to him because he loves you?"],["Nu ajungi la inima unui bărbat stând aproape goală pe stradă, ci te porți decent și îi arăți cine ești tu cu adevărat ca femeie.","You do not reach a man's heart by appearing almost naked in the street, but by acting modestly and showing him who you truly are as a woman."],["Poți fi frumoasă și atrăgătoare și fără să fii obscenă.","You can be beautiful and attractive without being obscene."],["O femeie nu are nevoie să se uite 1000 de bărbați la ea pe stradă, ci are nevoie doar de un bărbat care să o iubească drept soție pentru totdeauna.","A woman does not need a thousand men to look at her in the street; she needs only one man who will love her as his wife forever."],["Frumusețea unei femei nu este pentru cei de pe stradă, ci doar pentru cel care o iubește din toată inima doar pe ea.","A woman's beauty is not for passersby but for the one who loves her alone with all his heart."],["Femeile nu trebuie să întoarcă privirile bărbaților pe stradă, ci trebuie să își țină soțul atras de ele pentru totdeauna.","Women need not turn men's heads in the street; rather, they should keep their husbands attracted to them forever."],["Dacă o femeie este frumoasă, asta este un păcat? Nu.","If a woman is beautiful, is that a sin? No."],["Dacă unei fete îi place de un băiat, să nu se uite prima oară la banii lui, ci la inima lui.","If a girl likes a boy, she should look first not at his money but at his heart."],["Când un băiat și o fată se iubesc mult de tot, nu mai contează câți bani au în buzunar.","When a boy and a girl love each other deeply, it no longer matters how much money they have in their pockets."]]},{"ro":"Proverbe 5","en":"Proverbs 5","items":[["Oare cine aude și înțelege Adevărul cum va reacționa?","How will someone who hears and understands the Truth react?"],["După o spovedanie sinceră, sufletul devine curat și omul își schimbă înfățișarea și arată mai frumos.","After a sincere confession, the soul becomes clean, and a person's appearance changes and becomes more beautiful."],["Iubirea schimbă oameni.","Love changes people."],["Când ești mânios, uită-te într-o oglindă sau fă-ți un selfie și uită-te la tine și spune-ți ție însuți dacă îți place cum ai ajuns sau cum ești.","When you are angry, look in a mirror or take a selfie, look at yourself, and ask whether you like what you have become or who you are."],["De ce să fie rău când poate să fie bine?","Why should things be bad when they can be good?"],["Dumnezeu nu dă normă de rugăciune sau de stat la Biserică, ci mai degrabă este folositor ca fiecare să facă cât poate.","God does not impose a quota of prayer or time spent in church; rather, it is helpful for each person to do what they can."],["Nu e bine să faci pe polițistul în Biserică, pentru că cel care a venit la Biserică a simțit o chemare să vină și el la Biserică, și dacă îl sperii sau cerți din prima poate pleacă sau chiar nu mai vine niciodată, sau chiar crede că toți din biserică sunt așa.","Do not act like a police officer in church. Someone who comes to church has felt a calling to be there; if you frighten or scold them immediately, they may leave, never return, or think that everyone in church behaves that way."],["Niciun om nu este nefolositor în lumea aceasta, oricât de nesemnificativ ar fi.","No person is useless in this world, however insignificant they may seem."],["Toți oamenii contează în lumea aceasta.","Everyone matters in this world."],["Unii se mai întreabă: mai există iubire în lume (pentru căsătorie)?","Some still wonder: is there love in the world (for marriage)?"],["Nu încerca să iei iubirea altuia, ci caut-o pe a ta.","Do not try to take someone else's love; look for your own."],["Câteodată 1 + 1 nu dă 2; câteodată 1 + 1 = ❤.","Sometimes 1 + 1 does not equal 2; sometimes 1 + 1 = ❤."],["Nu te uita cum arată iubirea altuia și crede că ți s-ar potrivi și ție, ci mai degrabă caută iubirea care îți place ție.","Do not look at someone else's love and assume it would suit you; rather, seek the love that feels right for you."],["Păi ce, nu e liber fiecare să facă ce vrea (dar să nu deranjeze pe altul)?","Is everyone not free to do what they want (provided they do not disturb others)?"],["Fiecare să facă ce-i place.","Let everyone do what they enjoy."],["Dacă nu găsești pe cine îți place aproape, caută mai departe.","If you cannot find someone you like nearby, look further afield."],["Căsătorie vs. concubinaj: Cei căsătoriți își asumă o responsabilitate unul față de celălalt și își pecetluiesc iubirea cu un act și la biserică. Adică le spun tuturor: aceasta este iubirea noastră.","Marriage versus cohabitation: married people assume responsibility for one another and seal their love through a legal document and in church. They tell everyone: this is our love."],["Progresul nu este periculos, ci folosirea progresului în scop rău nu este bună.","Progress is not dangerous in itself; using progress for evil purposes is what is wrong."],["De ce bogații ar trebui să muncească: Dacă cineva s-a îmbogățit și stă și stă și nu face nimic, doar se lăfăie în bogăție, având prea mult timp liber la dispoziție, nu știe ce să facă și se duce în vacanțe, bea, ia droguri... ajunge rău, bogăția îi ia mințile. Dar dacă își caută o activitate plăcută să o facă opt ore în fiecare zi, adică să muncească ceva, e bucuros că face ceva, este împlinit de ceea ce face și după muncă se întoarce la bogăția sa și nu îl mai afectează cu nimic. Cazul miliardarului care lucrează ca taximetrist cu Lamborghiniul său.","Why the rich should work: If someone becomes rich and simply sits around doing nothing, luxuriating in wealth with too much free time, they may not know what to do and turn to holidays, drinking or drugs; things go wrong, and wealth clouds their mind. But if they find an enjoyable activity to do for eight hours each day — some kind of work — they are happy to do something, fulfilled by it, and return to their wealth after work without being harmed by it. Consider the example of a billionaire working as a taxi driver with his Lamborghini."],["Unii se luptă cu Dumnezeu și își închipuie că pot câștiga.","Some fight against God and imagine that they can win."],["Zice Dumnezeu: Let's go... cu Dumnezeu oricine câștigă mereu.","God says: Let's go... With God, anyone can always win."],["Dumnezeu mai mult dă lecții de învățătură oamenilor și pedepsește rar, ca un tată.","God mostly teaches people lessons and rarely punishes them, like a father."]]},{"ro":"Proverbe 6","en":"Proverbs 6","items":[["Cel ce se mândrește se crede mare, dar să se compare cu Dumnezeu și își va reveni imediat la starea sa.","The proud person thinks themselves great, but let them compare themselves with God and they will immediately return to their proper state."],["Statul care dă legi să se facă avortul în clinicile de stat își distruge viitorul.","A state that passes laws allowing abortions in state clinics destroys its own future."],["Când te întâlnești cu Dumnezeu (cu Adevărul), mai poți da înapoi? Din păcate, unii recunosc Adevărul, dar tot se întorc la ce făceau înainte.","When you encounter God (the Truth), can you still turn back? Sadly, some recognize the Truth but return to what they were doing before."],["Puțin s-a depărtat Domnul în vreme de necaz și mi-a fost frică.","The Lord withdrew a little in a time of trouble, and I was afraid."],["Dar dacă ești cu Dumnezeu, de ce să îți fie frică?","But if you are with God, why should you be afraid?"],["Toate cuvintele Domnului au putere în ele.","All the Lord's words carry power within them."],["În liniște, omul ar fi bine dacă s-ar cerceta pe sine însuși.","In silence, it would be good for a person to examine themselves."],["Doar în Dumnezeu omul își găsește pacea.","Only in God does a person find peace."],["Dă totul pentru soție și ea va da totul pentru tine.","Give everything for your wife, and she will give everything for you."],["Mereu un copil aduce fericire în familie.","A child always brings happiness to the family."],["Dacă nu ai parte de iubire maternă în copilărie, când ești adult vei avea inima de piatră (vei fi rece și crud).","If you do not receive maternal love in childhood, as an adult you will have a heart of stone (you will be cold and cruel)."]]},{"ro":"Proverbe 7","en":"Proverbs 7","items":[["Dumnezeu este dragoste nesfârșită și infinită.","God is endless and infinite love."],["Dragostea de Dumnezeu și de oameni schimbă omul total.","Love for God and for people transforms a person completely."],["Mai bine liniște în suflet cu puținul pe care îl ai decât să fii neliniștit și tulburat cu tot ce este în această lume.","Better to have peace in your soul with the little you possess than to be restless and troubled with everything in this world."],["Când Îl găsești pe Dumnezeu și Îl înțelegi, nu ai mai vrea să-I dai drumul niciodată.","When you find God and understand Him, you never want to let Him go."],["Cel care lucrează împotriva lui Dumnezeu sau care face lucruri rele nu va avea liniște niciodată.","Those who work against God or do evil things will never find peace."],["Nu este o rușine să-I spui lui Dumnezeu că ai greșit.","It is no shame to tell God that you have made a mistake."]]},{"ro":"Proverbe 8","en":"Proverbs 8","items":[["Lucifer nu știa că Dumnezeu este atotputernic când a vrut să își pună scaunul său de domnie deasupra lui Dumnezeu (nimeni dintre îngerii buni nu știa de asemenea lucrul acesta).","Lucifer did not know that God was almighty when he wanted to place his throne above God's (none of the good angels knew this either)."],["Lui Lucifer Dumnezeu i-a dat aproape totul, după Dumnezeu el era următorul, dar s-a mândrit și a căzut.","God gave Lucifer almost everything; he was next after God, but he became proud and fell."],["Iuda era apostol și tot a căzut.","Judas was an apostle, yet he fell."],["Nu te apuca de lucrurile lui Dumnezeu dacă nu ești măcar cu inima bună.","Do not undertake the things of God unless you at least have a good heart."],["Dumnezeu se uită la inimă și mai puțin la fapte.","God looks at the heart and less at deeds."],["Dumnezeu vrea ca toți oamenii și îngerii să fie fericiți.","God wants all people and angels to be happy."],["Dumnezeu face din tâlhari, curve, homosexuali, din toți stricații pământului oameni noi, numai să vrea. [Formulare originală a autorului.]","God makes new people out of robbers, prostitutes, homosexuals and all those the author describes as corrupt, if they only wish it. [Author's original religious wording; not an editorial characterization.]"],["Când omul aude pe Dumnezeu sau cuvintele Sale, simte că El este Adevărul.","When a person hears God or His words, they feel that He is the Truth."],["Dumnezeu așteaptă pe oricine până la sfârșitul vieții sale, poate-poate va vrea binele.","God waits for everyone until the end of their life, in the hope that they may desire goodness."],["Cel care minte, curvește sau se află în păcat el însuși simte starea rea în care se află.","Those who lie, fornicate or live in sin themselves feel the bad state they are in."],["Păcatul nu te mulțumește niciodată și nu te împlinește niciodată.","Sin never satisfies you and never fulfills you."],["Vrei să fii mare? Ajută-i pe toți.","Do you want to be great? Help everyone."],["Vrei să faci sau să începi să faci binele? Ia-o pas cu pas, treaptă cu treaptă.","Do you want to do good or begin doing good? Take it step by step, rung by rung."],["Nu sări treptele când urci spre Dumnezeu; așteaptă să te întărești bine în treapta pe care ești, deși chiar și în șase ore poți ajunge la desăvârșire.","Do not skip the steps as you ascend toward God; wait until you are firmly established on your current step, although you can reach perfection in as little as six hours."],["Cine fuge de Adevăr, va veni minciuna peste el și el va zice că aceea este Adevărul.","Whoever flees the Truth will be overtaken by falsehood and will call that falsehood the Truth."],["Cine fuge de adevăr va crede propriile sale minciuni.","Whoever flees the truth will believe their own lies."],["Daruri de la Dumnezeu au și alții din afara ortodoxiei (sibilele), dar tot de la Dumnezeu le au.","Others outside Orthodoxy also have gifts from God (the Sibyls), but those gifts still come from God."],["Cine se ia de cei mici ai lui Dumnezeu Îl supără pe Dumnezeu și nu va câștiga.","Whoever attacks God's little ones displeases God and will not prevail."],["Unde sunt dușmanii tăi, Israele? a zis Dumnezeu când arhanghelul Mihail a tăiat oștirea asiriană.","Where are your enemies, Israel? God said when the archangel Michael struck down the Assyrian army."],["Cine este cu Dumnezeu nu pierde niciodată.","Whoever is with God never loses."],["Dușmanilor lui Dumnezeu câteodată li se pare că câștigă, dar întotdeauna pierd.","God's enemies sometimes think they are winning, but they always lose."],["Dacă ești bogat, nu înseamnă că cei săraci ție îți sunt inferiori... acum ești bogat, acum ești sărac.","Being rich does not mean the poor are inferior to you... one moment you are rich, the next you are poor."],["La Dumnezeu nu există oameni superiori și inferiori; El îi iubește pe toți și ar vrea ca toți să fie la El și toți să fie fericiți.","To God there are no superior or inferior people; He loves everyone and wants them all to be with Him and happy."],["Dacă ești bogat, ai o șansă în plus să ajuți pe alții și să ajungi și bogat în rai.","If you are rich, you have an additional opportunity to help others and become rich in heaven as well."],["Nu cei puternici întotdeauna (David și Goliat).","It is not always the strong who prevail (David and Goliath)."],["Dacă ești sus în orice domeniu, nu disprețui pe cei de sub tine.","If you are at the top in any field, do not despise those below you."],["De multe ori turcii (mahomedani) au vrut să ne cucerească, fiind foarte numeroși, dar românii au câștigat aproape toate bătăliile, deși erau niște țărani care își apărau țara, credința și ce le era drag lor, iar turcii aveau armată profesionistă la acea vreme și erau foarte numeroși.","On many occasions the Turks (Muslims) sought to conquer us with great numbers, but the Romanians won almost all the battles, although they were peasants defending their country, faith and what was dear to them, while the Turks had a professional army at that time and were very numerous. [Historical assertion in the manuscript, not independently verified.]"],["Așa de tare a fost înfrângerea lui Mahomed Cuceritorul în fața românilor încât în istoria lor nu vor să mai pomenească acea înfrângere.","So great was Mehmed the Conqueror's defeat by the Romanians that, in their history, they do not want to mention that defeat. [Historical assertion in the manuscript, not independently verified.]"],["Unele lucruri nu sunt de vânzare niciodată.","Some things are never for sale."]]},{"ro":"Proverbe 9","en":"Proverbs 9","items":[["Unii oameni se întreabă de ce Dumnezeu îi iubește așa mult pe toți oamenii, dar ce tată nu și-ar iubi copiii și le-ar dori răul?","Some people wonder why God loves all people so much, but what father would not love his children and would wish them harm?"],["Cel mai trist lucru pe care l-au auzit oamenii de la Dumnezeu: „...și I-a părut rău lui Dumnezeu că i-a făcut pe oameni!” (Biblia, potopul lui Noe.)","The saddest thing people heard from God: “...and God regretted having made human beings!” (The Bible, Noah's flood.) [Author's paraphrase.]"],["Dar Dumnezeu s-a răzgândit și le-a mai dat o șansă oamenilor... și a zis că nu va mai face alt potop din nou... curcubeul.","But God changed His mind and gave people another chance... and said He would not bring another flood... the rainbow."],["La unii oameni le este frică chiar să afle Adevărul... dar până la urmă fiecare om este liber să facă ce vrea.","Some people are afraid even to discover the Truth... but in the end everyone is free to do what they want."],["Nu este bine să ajuți un om cu forța.","It is not good to force your help upon someone."],["Fiecare ce vrea aia primește, spre binele sau răul său.","Everyone receives what they desire, for their own good or harm."],["Cu unele ocazii nu te întâlnești decât o dată sau de două ori în viață.","Some opportunities come only once or twice in a lifetime."],["Dumnezeu este iubire infinită, păcat însă că nu toți vor așa ceva.","God is infinite love; sadly, not everyone wants such a thing."],["Odată ajuns în iad, e cam greu de ieșit de acolo.","Once in hell, it is rather difficult to get out."],["Din iad scapă cam puțini oameni, dar poate ceilalți de acolo vor avea o șansă să scape de acolo.","Few people escape hell, but perhaps the others there will have a chance to escape."],["Tratează-i pe toți oamenii egal și la fel și nu forța pe nimeni la nimic fără voia lor.","Treat everyone equally and alike, and force no one to do anything against their will."],["Banii, dacă nu știi să-i stăpânești, îți întunecă mințile și îți împietresc inima.","If you do not know how to master money, it darkens your mind and hardens your heart."],["Femeile par că se apropie mai repede de Dumnezeu.","Women seem to draw closer to God more quickly."]]},{"ro":"Proverbe 10","en":"Proverbs 10","items":[["Dumnezeu, abis de înțelepciune nesfârșită.","God, an abyss of endless wisdom."],["Pentru cei care vor să facă avort: ție ți-ar fi plăcut să te avorteze părinții tăi?","For those considering abortion: would you have liked your parents to have aborted you?"],["Dacă tu te-ai născut, de ce nu lași și pe un copil să se nască?","If you were born, why not let a child be born too?"],["Cine află Adevărul, ce crezi că ar trebui să facă?","What do you think someone who discovers the Truth should do?"],["A obligat Dumnezeu vreodată pe cineva să stea cu El?","Has God ever forced anyone to stay with Him?"],["După păcat (greșeală) urmează frica; în ele nu îți vei afla vreodată liniștea, pacea și bucuria.","After sin (a mistake) comes fear; in these you will never find tranquility, peace and joy."],["Scopul vieții este o perioadă de timp în care te hotărăști cu cine să mergi după, cu Dumnezeu sau cu diavolul.","Life is a period in which you decide whom to follow afterwards, God or the devil."],["Singur pe pământ îți hotărăști soarta, unde vei ajunge.","On earth you decide your own fate and where you will end up."],["Te forțează cineva să fii cu Dumnezeu sau cu diavolul? Tu alegi ce vrei.","Does anyone force you to be with God or the devil? You choose what you want."],["Fii bun și vei schimba lumea, pentru că alții vor vedea exemplul și vor face și ei la fel.","Be good and you will change the world, because others will see your example and do likewise."],["Credința în Dumnezeu și dragostea se simt.","Faith in God and love are felt."],["Când Dumnezeu vrea să facă ceva, Îl poate opri cineva?","When God wants to do something, can anyone stop Him?"]]},{"ro":"Proverbe 11","en":"Proverbs 11","items":[["Nu erai tu cel mai strălucit, arhanghele?","Were you not the most radiant, archangel?"],["Nu era ceata ta cea mai minunată?","Was your host not the most wonderful?"],["Nu erați voi cei dintâi?","Were you not the foremost?"],["Ce vă mai trebuia, ce nu aveați?","What else did you need? What did you lack?"],["A uitat Dumnezeu ceva să vă dea oare?","Did God forget to give you anything?"],["Nu erai tu preferatul lui Dumnezeu?","Were you not God's favorite?"],["Acum nici în oglindă nu te mai uiți.","Now you do not even look in the mirror."],["De ce nu vii înapoi acum când totul este așa ușor?","Why do you not return now, when everything is so easy?"]]},{"ro":"Proverbe 12 — 29 august 2024","en":"Proverbs 12 — 29 August 2024","items":[["De obicei oamenii își amintesc binele care se face, nu răul.","Usually people remember the good that is done, not the evil."],["Nu cel ce dă mai mulți bani la săraci este mai mare, ci cei ce dau din puținul lor ce le-a mai rămas.","The greatest is not the one who gives the most money to the poor, but those who give from the little they have left."],["Oamenii văd binele sau răul pe care-l faci, dar Dumnezeu vede în tot străfundul adâncurilor tuturor.","People see the good or evil you do, but God sees into the deepest depths of everyone."],["Nu toți oamenii care par răi sunt răi în ochii lui Dumnezeu.","Not everyone who appears wicked is wicked in God's eyes."],["Oamenii răi total sunt foarte rari. (Auzită de undeva.)","Entirely wicked people are very rare. (Heard somewhere; source unspecified.)"],["Oameni buni se ascund și în cei răi câteodată.","Sometimes good people are hidden within bad ones."]]},{"ro":"Proverbe 12 — 7 septembrie 2024","en":"Proverbs 12 — 7 September 2024","items":[["Iubirea te poartă pe tărâmul dragostei.","Love carries you into the realm of affection."],["Când ești îndrăgostit, simți că ești din nou în rai.","When you are in love, you feel as though you are in paradise again."],["Când ești îndrăgostit, n-ai vrea să o pierzi niciodată pe ea.","When you are in love, you never want to lose her."],["Când ești îndrăgostit, dai totul pentru ea și ea dă totul pentru tine.","When you are in love, you give everything for her and she gives everything for you."],["Când ești îndrăgostit, ești nebun cu acte legale.","When you are in love, you are officially certified crazy."],["Când ești îndrăgostit, întotdeauna vrei să fii cu ea.","When you are in love, you always want to be with her."]]},{"ro":"Proverbe 13","en":"Proverbs 13","items":[["Psalmii sunt Cuvântul lui Dumnezeu în gura și inima omului.","The Psalms are the Word of God in the mouth and heart of a human being."],["Domnul Iisus Hristos zice: „Prietene, ai grijă că oricând poți cădea!”","The Lord Jesus Christ says: “Friend, be careful, for you can fall at any moment!” [Author's formulation; not a verified biblical quotation.]"],["Dansul este o bucurie a sufletului și inimii exprimată prin trup.","Dance is a joy of the soul and heart expressed through the body."],["Omul se roagă și Dumnezeu este deja acolo.","A person prays, and God is already there."],["Dragostea nu se vede, dar se simte.","Love cannot be seen, but it can be felt."],["Dumnezeu călătorește într-un Prezent continuu.","God travels in a continuous Present."],["Câteodată trebuie să îți amintești trecutul ca să vezi prezentul și viitorul.","Sometimes you must remember the past to see the present and the future."]]},{"ro":"Proverbe, maxime și aforisme creștin-ortodoxe","en":"Orthodox Christian Proverbs, Maxims and Aphorisms","items":[["În credință cuvintele prind putere.","In faith, words gain power."],["Unii oameni vor să fie ajutați de Dumnezeu, dar unii nu.","Some people want to be helped by God, but others do not."],["Câteodată, datorită mândriei și egoismului nostru, nu vedem ajutorul dat de Dumnezeu prin aproapele nostru.","Sometimes, because of our pride and selfishness, we fail to see the help God gives us through our neighbor."],["Dacă te-ai mândrit, câteodată faci o greșeală mică ca să îți revii, decât să stai în mândrie.","If you have become proud, sometimes it is better to make a small mistake and come to your senses than to remain in pride."],["Dacă te-ai mândrit, gândește-te că ești în fața Mântuitorului Iisus Hristos și a Maicii Domnului și vei lăsa capul în jos și nu te vei mai mândri.","If you have become proud, imagine yourself standing before the Savior Jesus Christ and the Mother of God; you will bow your head and cease to be proud."],["În timpul Sfintei Liturghii, pacea Duhului Sfânt coboară în sufletele credincioșilor care sunt atenți la ea.","During the Divine Liturgy, the peace of the Holy Spirit descends into the souls of the faithful who attend to it."],["În timpul Sfintei Liturghii clipele devin ore și orele milenii.","During the Divine Liturgy, moments become hours and hours become millennia."]]}]''')
paths={"ro":"/wisdom/","en":"/en/wisdom/"}
labels={"ro":"Diamantele Înțelepciunii","en":"Diamonds of Wisdom"}
subtitles={"ro":"Dualismul Latent","en":"Latent Dualism"}
notes={"ro":"Ediție de lectură a manuscriselor 2024–2027, cu ortografie normalizată și traducere în engleză. Reflecțiile exprimă perspectiva autorului; afirmațiile istorice, teologice și psihologice nu sunt prezentate ca fapte verificate. Unele expresii și parafraze pot avea precedente; colecția nu constituie o certificare a originalității.","en":"Reading edition of the 2024–2027 manuscripts, with normalized Romanian spelling and an English translation. These reflections express the author's perspective; historical, theological and psychological claims are not presented as verified facts. Some expressions and paraphrases may have precedents; the collection is not a certification of originality."}
intro={"ro":"Dualismul Latent explorează distanța posibilă dintre aparență și realitatea interioară: slăbiciune și putere, bunătate și răutate, frică și curaj. Expresia «în spatele» poate desemna o latură a aceleiași persoane ori o altă persoană. Aceasta este o interpretare editorială, nu o revendicare de prioritate filozofică.","en":"Latent Dualism explores the possible distance between appearances and inner reality: weakness and strength, goodness and wickedness, fear and courage. The phrase ‘behind’ may refer to an aspect of the same person or to another person. This is an editorial interpretation, not a claim of philosophical priority."}
css="""<style>:root{color-scheme:dark;--gold:#e5c27b;--muted:#c0bbc1}*{box-sizing:border-box}body{margin:0;background:#111014;color:#f4f0e9;font:17px/1.65 system-ui,sans-serif}header,main,footer{max-width:980px;margin:auto;padding:1.2rem clamp(1rem,4vw,2.5rem)}header{display:flex;flex-wrap:wrap;justify-content:space-between;align-items:center;gap:1rem;border-bottom:1px solid #39343a}a{color:var(--gold)}nav{display:flex;gap:1rem;flex-wrap:wrap}a:focus-visible,input:focus-visible{outline:2px solid var(--gold);outline-offset:3px}.brand{font-weight:750;letter-spacing:.1em;text-decoration:none}h1{font-size:clamp(2rem,6vw,4rem);line-height:1.1;margin:.3em 0;color:var(--gold)}h2{font-size:1.35rem;margin-top:2rem;color:var(--gold)}.eyebrow{letter-spacing:.15em;font-size:.8rem;color:var(--gold)}.note{color:var(--muted);font-size:.93rem;border-left:2px solid #9a7946;padding-left:1rem}ol{padding-left:1.8rem}li{padding:.75rem .4rem;border-bottom:1px solid #302d35}li::marker{color:var(--gold)}input{font:inherit;width:100%;padding:.75rem;background:#1e1a22;color:white;border:1px solid #8e754e;border-radius:.3rem}.toc{display:flex;gap:.45rem 1rem;flex-wrap:wrap;font-size:.9rem}.toc a{display:inline-block}small{color:var(--muted)}[hidden]{display:none!important}</style>"""
for lang,route in paths.items():
    ro=lang=="ro"; other="en" if ro else "ro"; home="/" if ro else "/en/"
    title=labels[lang]+" — "+subtitles[lang]+" | Adrian Gheorghe"
    description=("Colecție de aforisme, proverbe și reflecții filozofice și spirituale de Adrian Gheorghe." if ro else "A collection of aphorisms, proverbs, philosophical and spiritual reflections by Adrian Gheorghe.")
    metadata='<meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>'+escape(title)+'</title><meta name="description" content="'+escape(description,quote=True)+'"><meta name="robots" content="index, follow"><link rel="canonical" href="'+escape(origin+route,quote=True)+'">'
    for l,p in paths.items(): metadata+='<link rel="alternate" hreflang="'+l+'" href="'+escape(origin+p,quote=True)+'">'
    metadata+='<link rel="alternate" hreflang="x-default" href="'+escape(origin+paths["ro"],quote=True)+'"><meta property="og:title" content="'+escape(title,quote=True)+'"><meta property="og:description" content="'+escape(description,quote=True)+'"><meta property="og:url" content="'+escape(origin+route,quote=True)+'"><meta property="og:site_name" content="WARP Digital King"><meta property="og:type" content="article">'
    schema={"@context":"https://schema.org","@type":"CreativeWork","name":labels[lang],"headline":title,"url":origin+route,"inLanguage":lang,"author":{"@type":"Person","@id":origin+"/#artist","name":"Adrian Gheorghe","alternateName":"WARP Digital King"},"isPartOf":{"@id":origin+"/#website"}}
    metadata+='<script type="application/ld+json">'+json.dumps(schema,ensure_ascii=False).replace("<","\\u003c")+'</script>'
    navigation='<header><a class="brand" href="'+home+'">WARP DIGITAL KING</a><nav><a href="'+home+'">'+("Acasă" if ro else "Home")+'</a><a href="'+paths[other]+'" hreflang="'+other+'" lang="'+other+'">'+("English" if ro else "Română")+'</a></nav></header>'
    toc='<nav class="toc" aria-label="'+("Cuprins" if ro else "Contents")+'">'+"".join('<a href="#section-'+str(i)+'">'+escape(s[lang])+'</a>' for i,s in enumerate(sections))+'</nav>'
    content=""; total=0
    for i,s in enumerate(sections):
        content+='<section id="section-'+str(i)+'"><h2>'+escape(s[lang])+'</h2><ol start="'+str(total+1)+'">'
        for pair in s["items"]:
            total+=1
            content+='<li>'+escape(pair[0 if ro else 1])+'</li>'
        content+='</ol></section>'
    search='<label for="wisdom-search">'+("Caută în colecție" if ro else "Search the collection")+'</label><input id="wisdom-search" type="search"><p id="wisdom-count" aria-live="polite">'+str(total)+'</p>'
    js="""<script>(()=>{const input=document.getElementById('wisdom-search'),entries=[...document.querySelectorAll('main li')],count=document.getElementById('wisdom-count');input.addEventListener('input',()=>{const q=input.value.toLocaleLowerCase().trim();let n=0;for(const e of entries){e.hidden=!e.textContent.toLocaleLowerCase().includes(q);if(!e.hidden)n++}count.textContent=n+' / '+entries.length;});})();</script>"""
    html='<!doctype html><html lang="'+lang+'"><head>'+metadata+css+'</head><body>'+navigation+'<main><p class="eyebrow">WARP DIGITAL KING / 2027</p><h1>'+labels[lang]+'</h1><h2>'+subtitles[lang]+'</h2><p><strong>Adrian Gheorghe</strong> · 2024–2027</p><p>'+escape(intro[lang])+'</p><p class="note">'+escape(notes[lang])+'</p>'+toc+search+content+'</main><footer><p>© Adrian Gheorghe · WARP Digital King</p></footer>'+js+'</body></html>'
    dest=root/route.strip("/")/"index.html"; dest.parent.mkdir(parents=True,exist_ok=True); dest.write_text(html,encoding="utf-8")
    assert total==sum(len(s["items"]) for s in sections)
    for page in [root/home.strip("/")/"index.html",root/home.strip("/")/"music/index.html",root/home.strip("/")/"press/index.html"]:
        if not page.is_file(): continue
        h=page.read_text(encoding="utf-8")
        link='<a class="warp-catalog-link" href="'+route+'">'+labels[lang]+'</a>'
        if 'href="'+route+'"' not in h:
            if re.search(r"</nav\s*>",h,re.I): h=re.sub(r"</nav\s*>",lambda m:link+m.group(),h,count=1,flags=re.I)
            else: h=re.sub(r"</body\s*>",lambda m:'<p>'+link+'</p>'+m.group(),h,count=1,flags=re.I)
            page.write_text(h,encoding="utf-8")
    print("WISDOM PASS",route,total,"entries")
ns="http://www.sitemaps.org/schemas/sitemap/0.9"
ET.register_namespace("",ns)
sitemap=root/"sitemap.xml"
tree=ET.parse(sitemap)
known={e.text for e in tree.getroot().iter("{"+ns+"}loc")}
for route in paths.values():
    if origin+route not in known:
        node=ET.SubElement(tree.getroot(),"{"+ns+"}url"); ET.SubElement(node,"{"+ns+"}loc").text=origin+route
tree.write(sitemap,encoding="utf-8",xml_declaration=True)
WARP_WISDOM_PY


# WARP DIGITAL ART — bilingual exhibition catalog and published TikTok works.
python3 - "$origin" <<'WARP_ART_PY'
from pathlib import Path
from html import escape
import json,re,sys,xml.etree.ElementTree as ET
root=Path("public")
origin=sys.argv[1].rstrip("/")
groups=json.loads(r'''[["Timp, putere și cunoaștere","Time, Power & Knowledge",[["Zeița Dreptății – Portalul Timpului","Lady Justice – The Portal of Time"],["Stăpânul Timpului – Mecanismul Cosmic","Key Time Master – Cosmic Clockwork"],["Gardianul Cheilor Eternității","Guardian of the Keys of Eternity"],["Durerea Regelui Cosmic","The Cosmic King's Sorrow"],["Tronul Inimii Goale","Throne of the Empty Heart"],["Dansul din Altă Dimensiune","Dance from Another Dimension"],["Maeștrii Cuvintelor – Portalul Cunoașterii","Masters of Words – The Portal of Knowledge"]]],["Renașterea digitală WARP","WARP Digital Renaissance",[["Imperiul Cosmic de Neon","Neon Cosmic Empire"],["Eroarea Eternității","The Glitch of Eternity"],["Orașul Formelor Imposibile","City of Impossible Forms"],["Ascensiunea Renașterii Electronice","Electronic Renaissance Ascension"],["Galeria Renașterii de Neon","Neon Renaissance Gallery"],["Renașterea prin Sunet","Rebirth Through Sound"],["Renașterea Universului","Cosmic Renaissance"],["Noapte Înstelată în Era Digitală","Starry Night in the Digital Age"],["Arcul de la Sfârșitul Timpului","Arc at the End of Time"],["Ultima Lumină a Lumii","The Last Light of the World"]]],["Arta sacră și arhitectura bizantină","Sacred Art & Byzantine Architecture",[["Biserica Luminii de Aur","Church of Golden Light"],["Sanctuarul de Aur","The Golden Sanctuary"],["Altarul Luminii de Cristal","Altar of Crystal Light"],["Lumina Rugăciunii","The Light of Prayer"]]]]''')
posts=json.loads(r'''["7707407986049797398","7707408140744150294","7707408260084616470","7707408431321238806","7707408669629025558","7707408900340845846","7707409050199231766","7707409282651786518","7707409501695053078","7707409663792303382"]''')
routes={"ro":"/art/","en":"/en/art/"}
css="""<style>:root{color-scheme:dark;--gold:#e5c27b}*{box-sizing:border-box}body{margin:0;background:#111014;color:#f4eee4;font:17px/1.6 system-ui,sans-serif}header,main,footer{max-width:1100px;margin:auto;padding:1.4rem clamp(1rem,4vw,2.4rem)}header{display:flex;flex-wrap:wrap;justify-content:space-between;align-items:center;gap:1rem;border-bottom:1px solid #554631}nav{display:flex;flex-wrap:wrap;gap:1rem}a{color:var(--gold)}a:focus-visible,button:focus-visible{outline:2px solid var(--gold);outline-offset:3px}h1{font-size:clamp(2rem,7vw,4rem);line-height:1.1}h1,h2{color:var(--gold)}h3{margin:.5rem 0}small,.note{color:#c6bec7}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,290px),1fr));gap:1rem}.tile{background:#1d1b22;border:1px solid #62533a;padding:1rem;border-radius:8px}.num{color:var(--gold);letter-spacing:.1em;font-size:.8rem}iframe{display:block;width:100%;height:520px;max-width:325px;border:0;margin:1rem auto}.brand{font-weight:bold;letter-spacing:.08em;text-decoration:none}.eyebrow{letter-spacing:.13em;color:var(--gold);font-size:.85rem}button{background:#2a2520;color:var(--gold);border:1px solid #a48a56;padding:.6rem 1rem;border-radius:5px;font:inherit;cursor:pointer}</style>"""
for lang,route in routes.items():
    i=0 if lang=="ro" else 1; other="en" if i==0 else "ro"; home="/" if i==0 else "/en/"
    label="Artă digitală" if i==0 else "Digital Art"
    title="WARP Digital Art — Adrian Gheorghe"
    description=("Expoziție de artă digitală asistată de AI, suprarealism, renaștere digitală și arhitectură sacră." if i==0 else "An exhibition of AI-assisted digital art, surrealism, digital renaissance and sacred architecture.")
    head='<meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>'+title+'</title><meta name="description" content="'+escape(description,quote=True)+'"><meta name="robots" content="index, follow"><link rel="canonical" href="'+origin+route+'">'
    for l,path in routes.items():head+='<link rel="alternate" hreflang="'+l+'" href="'+origin+path+'">'
    head+='<link rel="alternate" hreflang="x-default" href="'+origin+routes["ro"]+'"><meta property="og:title" content="'+title+'"><meta property="og:description" content="'+escape(description,quote=True)+'"><meta property="og:url" content="'+origin+route+'"><meta property="og:site_name" content="WARP Digital King">'
    schema={"@context":"https://schema.org","@type":"CollectionPage","name":title,"description":description,"url":origin+route,"inLanguage":lang,"about":{"@id":origin+"/#artist"},"isPartOf":{"@id":origin+"/#website"}}
    head+='<script type="application/ld+json">'+json.dumps(schema,ensure_ascii=False)+'</script>'
    nav='<header><a class="brand" href="'+home+'">WARP DIGITAL KING</a><nav><a href="'+home+'">'+("Acasă" if i==0 else "Home")+'</a><a href="'+home+'wisdom/">'+("Filozofie" if i==0 else "Philosophy")+'</a><a href="'+routes[other]+'" hreflang="'+other+'" lang="'+other+'">'+("English" if i==0 else "Română")+'</a></nav></header>'
    archive_note=("Catalog de 21 de imagini recuperate din arhiva creativă, cu titluri de expoziție propuse în română și engleză. Fișierele originale nu sunt încă găzduite pe site. Nu există o asociere verificată între fiecare titlu din catalog și fiecare postare TikTok." if i==0 else "Catalog of 21 images recovered from the creative archive, with proposed bilingual exhibition titles. The original image files are not yet hosted on this website. Individual catalog titles have not been verified against individual TikTok posts.")
    body='<main><p class="eyebrow">WARP DIGITAL ART / 2027</p><h1>'+label+'</h1><p><strong>Adrian Gheorghe × ChatGPT</strong></p><p>'+escape(description)+'</p><p class="note">'+escape(archive_note)+'</p>'
    n=0
    for group in groups:
        body+='<section><h2>'+escape(group[i])+'</h2><div class="grid">'
        for pair in group[2]:
            n+=1;body+='<article class="tile"><span class="num">WDA '+str(n).zfill(3)+'</span><h3>'+escape(pair[i])+'</h3><small lang="'+other+'">'+escape(pair[1-i])+'</small></article>'
        body+='</div></section>'
    body+='<section><h2>'+("Expoziția publicată pe TikTok" if i==0 else "Published TikTok exhibition")+'</h2><p>'+("10 postări de artă pop-art suprarealistă din 12 noiembrie 2026. Redarea se deschide la cerere, prin TikTok." if i==0 else "10 surrealist pop-art posts from 12 November 2026. Playback is loaded on request through TikTok.")+'</p><div class="grid">'
    for j,pid in enumerate(posts,1):
        link="https://www.tiktok.com/@digital.king59/video/"+pid
        body+='<article class="tile"><h3>Pop Art / '+str(j).zfill(2)+'</h3><p><a href="'+link+'">'+("Postarea originală" if i==0 else "Original post")+'</a></p><button class="load-art" type="button" data-id="'+pid+'">'+("Redă pe site" if i==0 else "Play here")+'</button><div class="player"></div></article>'
    body+='</div></section><p>'+("Expoziție artistică. Lucrările nu sunt oferite spre vânzare." if i==0 else "Art exhibition. The works are not offered for sale.")+'</p></main>'
    js="""<script>document.querySelectorAll('.load-art').forEach(b=>b.addEventListener('click',()=>{if(!/^\d+$/.test(b.dataset.id))return;let f=document.createElement('iframe');f.src='https://www.tiktok.com/player/v1/'+b.dataset.id+'?autoplay=0';f.title='TikTok digital art';f.allow='fullscreen';f.allowFullscreen=true;b.nextElementSibling.appendChild(f);b.disabled=true;}));</script>"""
    p=root/route.strip("/")/"index.html";p.parent.mkdir(parents=True,exist_ok=True)
    p.write_text('<!doctype html><html lang="'+lang+'"><head>'+head+css+'</head><body>'+nav+body+'<footer>© Adrian Gheorghe · WARP Digital King</footer>'+js+'</body></html>',encoding="utf-8")
    assert n==21
    for name in ["index.html","music/index.html","press/index.html","wisdom/index.html","tiktok/index.html"]:
        page=root/home.strip("/")/name
        if not page.is_file():continue
        h=page.read_text(encoding="utf-8")
        if 'href="'+route+'"' not in h:
            link='<a class="warp-catalog-link" href="'+route+'">'+label+'</a>'
            if re.search(r"</nav\s*>",h,re.I):h=re.sub(r"</nav\s*>",lambda m:link+m.group(),h,count=1,flags=re.I)
            else:h=re.sub(r"</body\s*>",lambda m:'<p>'+link+'</p>'+m.group(),h,count=1,flags=re.I)
            page.write_text(h,encoding="utf-8")
    print("ART PASS",route,n,"catalog entries",len(posts),"TikTok links")
ns="http://www.sitemaps.org/schemas/sitemap/0.9"
ET.register_namespace("",ns)
sitemap=root/"sitemap.xml";tree=ET.parse(sitemap)
known={e.text for e in tree.getroot().iter("{"+ns+"}loc")}
for route in routes.values():
    if origin+route not in known:
        node=ET.SubElement(tree.getroot(),"{"+ns+"}url");ET.SubElement(node,"{"+ns+"}loc").text=origin+route
tree.write(sitemap,encoding="utf-8",xml_declaration=True)
WARP_ART_PY


# WARP DIGITAL ART — original artwork previews, uploaded as a single ZIP.
python3 - <<'WARP_ART_IMAGES_PY'
from pathlib import Path
import re, zipfile
root=Path("public")
archive=Path("warp-art-images.zip")
if archive.is_file():
    expected={f"wda-{i:03d}.webp" for i in range(1,22)}
    target=root/"art"/"images"
    target.mkdir(parents=True,exist_ok=True)
    with zipfile.ZipFile(archive) as z:
        assert set(z.namelist())==expected, "Unexpected gallery archive entries"
        assert z.testzip() is None, "Damaged gallery archive"
        for name in sorted(expected):
            info=z.getinfo(name)
            assert 0<info.file_size<=5_000_000, "Invalid artwork size"
            data=z.read(name)
            assert data[:4]==b"RIFF" and data[8:12]==b"WEBP", "Invalid artwork format"
            (target/name).write_bytes(data)
    for lang,page in [("ro",root/"art/index.html"),("en",root/"en/art/index.html")]:
        h=page.read_text(encoding="utf-8")
        def artwork(m):
            ident=m.group(1)
            title=m.group(2)
            url="/art/images/wda-"+ident+".webp"
            alt=title.replace('"',"&quot;")
            return m.group(0)+'<a class="art-image" href="'+url+'"><img loading="lazy" decoding="async" src="'+url+'" alt="'+alt+'"></a>'
        h,count=re.subn(r'<span class="num">WDA (\d{3})</span><h3>(.*?)</h3>',artwork,h)
        assert count==21, "Missing catalog entries"
        note=("Expoziție cu 21 de lucrări recuperate din arhiva creativă, afișate în versiuni WebP optimizate, cu titluri de expoziție în română și engleză. Postările TikTok sunt prezentate separat; asocierea individuală nu a fost verificată." if lang=="ro" else "Exhibition of 21 artworks recovered from the creative archive, displayed as optimized WebP images with bilingual exhibition titles. TikTok posts are presented separately; individual matches have not been verified.")
        h=re.sub(r'<p class="note">.*?</p>',lambda m:'<p class="note">'+note+'</p>',h,count=1)
        css='<style>.art-image{display:block;background:#111014;border-radius:4px;overflow:hidden;margin:.7rem 0}.art-image img{display:block;width:100%;height:auto;max-height:520px;object-fit:contain}.art-image:focus-visible{outline:2px solid #e5c27b}</style>'
        h=h.replace("</head>",css+"</head>",1)
        page.write_text(h,encoding="utf-8")
        print("ART IMAGES PASS",lang,count)
else:
    print("ART IMAGES: archive not yet uploaded; catalog remains accessible")
WARP_ART_IMAGES_PY
