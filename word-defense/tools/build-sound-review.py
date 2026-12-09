"""Build a local audition page from the editable Markdown review."""
import html
import os
import re
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
DOC = ROOT / "docs" / "sfx-review.md"
LINK = re.compile(r"\[([^\]]+)\]\(([^)]+)\)")
AUDIO = {".wav", ".ogg", ".mp3"}


def cell_markup(cell):
    parts = []
    last = 0
    for match in LINK.finditer(cell):
        parts.append(html.escape(cell[last:match.start()]))
        name, url = match.groups()
        label = html.escape(name)
        clip = None
        remote = re.fullmatch(r"https://freesound.org/people/[^/]+/sounds/(\d+)/?", url)
        if remote:
            clip = BUILD / "sfx-review-previews" / ("fs-" + remote[1] + ".mp3")
        elif not url.startswith(("http:", "https:")):
            path = (DOC.parent / unquote(url)).resolve()
            if path.suffix.lower() in AUDIO:
                clip = path
            url = os.path.relpath(path, BUILD)
        if clip and clip.is_file():
            source = html.escape(os.path.relpath(clip, BUILD), quote=True)
            parts.append(f'<button type="button" data-audio="{source}">▶ {label}</button>')
            if remote:
                parts.append(f' <a href="{html.escape(url, quote=True)}" target="_blank" rel="noopener">원본</a>')
        else:
            parts.append(f'<a href="{html.escape(url, quote=True)}">{label}</a>')
        last = match.end()
    parts.append(html.escape(cell[last:]))
    return "".join(parts).replace(chr(96), "")


def review_tables(markdown):
    title = ""
    rows = []
    for line in markdown.splitlines() + [""]:
        if line.startswith("|"):
            cells = [cell.strip() for cell in line.strip("|").split("|")]
            if not all(re.fullmatch("[-: ]+", cell) for cell in cells):
                rows.append(cells)
            continue
        if len(rows) > 1:
            yield title, rows
        rows = []
        if line.startswith(("## ", "### ")):
            title = line.lstrip("# ").strip()


def build():
    out = []
    for title, rows in review_tables(DOC.read_text()):
        headers = rows[0]
        body = []
        for cells in rows[1:]:
            body.append("<tr>" + "".join(f'<td>{cell_markup(c)}</td>' for c in cells) + "</tr>")
        th = "".join(f"<th>{html.escape(c)}</th>" for c in headers)
        out.append(f'<section><h2>{html.escape(title)}</h2><div class="scroll"><table><thead><tr>{th}</tr></thead><tbody>{"".join(body)}</tbody></table></div></section>')
    page = """<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Word Zombie Defence · 소리 검토</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#121821;color:#f0f1ec;font:16px/1.6 system-ui,sans-serif}main,header{max-width:1100px;margin:auto;padding:1rem 1.4rem}h1{font-size:2rem;line-height:1.1;margin:1rem 0 .5rem}h2{font-size:1.25rem;margin:1.6rem 0 .3rem;color:#ffd098}p{margin:.5rem 0}a{color:#a9d3ee}button{border:1px solid #536773;background:#273742;color:white;border-radius:.4rem;padding:.4rem .65rem;cursor:pointer;font:inherit;text-align:left;margin:.1rem}button:focus-visible,button:hover{background:#375561}button[aria-pressed=true]{border-color:#ffd098;color:#ffddaa}aside{position:sticky;top:0;background:#1e2a35;z-index:2;border-bottom:1px solid #6c807f}aside>div{max-width:1100px;margin:auto;padding:.5rem 1.4rem;display:flex;align-items:center;gap:1rem}aside audio{max-width:58%;height:36px}table{border-collapse:collapse;width:100%;font-size:.92rem}td,th{text-align:left;border-bottom:1px solid #36414d;padding:.45rem .6rem;vertical-align:top}th{color:#acc0cc}td:first-child{font-weight:600;min-width:6rem}.scroll{overflow-x:auto}textarea{background:#17212d;color:white;width:100%;padding:.7rem;border:1px solid #52626b;border-radius:.4rem;font:inherit}label{display:block;font-weight:bold;margin-top:1rem}
</style><header><h1>Word Zombie Defence</h1><p>소리 검토 · ▶를 눌러 현재 소리와 후보를 번갈아 들어보세요. <a href="../docs/sfx-review.md">검토 원본 열기</a></p></header>
<aside><div><audio controls preload="none" id="player"></audio><span id="now" role="status">재생할 소리를 선택하세요.</span></div></aside>
<main><label for="notes">선택 메모</label><textarea id="notes" rows="2" placeholder="예: 폭죽 F4 / 활 W1B / 나머지 보류"></textarea>
<button type="button" id="copy">선택 메모 복사</button> <span id="copied" role="status"></span>
""" + "\n".join(out) + """
</main><script>
const player=document.getElementById('player'), nowPlaying=document.getElementById('now');
let selected=null;
document.addEventListener('click',async event=>{
 const button=event.target.closest('button[data-audio]'); if(!button)return;
 if(selected)selected.removeAttribute('aria-pressed');selected=button;button.setAttribute('aria-pressed','true');
 player.src=button.dataset.audio;nowPlaying.textContent=button.textContent.slice(2);
 try{await player.play()}catch{nowPlaying.textContent='파일을 열 수 없어요. 검토 원본의 링크를 확인해 주세요.'}
});
const notes=document.getElementById('notes'), key='word-zombie-defence-sound-review';
try{notes.value=localStorage.getItem(key)||''}catch{}
notes.addEventListener('input',()=>{try{localStorage.setItem(key,notes.value)}catch{}});
document.getElementById('copy').addEventListener('click',async()=>{
 notes.select();let ok=false;
 try{await navigator.clipboard.writeText(notes.value);ok=true}catch{try{ok=document.execCommand('copy')}catch{}}
 document.getElementById('copied').textContent=ok?'복사했어요. 채팅에 붙여넣어 주세요.':'선택된 메모를 복사해 주세요.';
});
</script></html>"""
    BUILD.mkdir(exist_ok=True)
    (BUILD / "sfx-review.html").write_text(page, encoding="utf-8")
    print(f"{len(out)} tables, {page.count('data-audio=')} audio buttons")


if __name__ == "__main__":
    build()
