"""Build a standalone comparison using only the marked text crops."""
import base64
import html
import json
from pathlib import Path
import sys
from metrics import load, METHODS, edits, stats

labels = ["原灰度", "增强灰度", "全局 Otsu", "局部 Sauvola", "增强后黑白"]
folder = Path(sys.argv[1])
data = load(folder / "results.json")
total, errors = stats(data)
rows = []
for r in data:
    pictures = []
    for m, label in zip(METHODS, labels):
        encoded = base64.b64encode((folder / r["id"] / (m + ".png")).read_bytes()).decode()
        text = r["prediction"][m]
        result = html.escape(" ".join(text.splitlines())) or "未识别出文字"
        pictures.append(f'<figure><figcaption>{label}<b>编辑距离 {edits(r["reference"], text)}</b></figcaption>'
                        f'<div><img alt="{label}" src="data:image/png;base64,{encoded}"></div>'
                        f'<small>识别结果　{result}</small></figure>')
    rows.append(f'<article hidden><h2>{r["id"]}　{r["title"]}</h2>'
                f'<p>人工抄录　{html.escape(r["reference"])}</p>{"".join(pictures)}</article>')
buttons = "".join(f'<option>{r["id"]}　{r["title"]}</option>' for r in data)
rates = "".join(f'<td>{label}<strong>{count/total:.2%}</strong>{count} 处编辑</td>'
                for label, count in zip(labels, errors))
out = """<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>ScanLite · 课堂照片对照</title>
<style>
*{box-sizing:border-box}body{margin:0 auto;background:#f7f5f0;color:#20314b;max-width:930px;padding:28px 16px 45px;font:16px/1.6 "PingFang SC",sans-serif}
header,figcaption,nav{display:flex;align-items:center;justify-content:space-between;gap:10px}
header{border-bottom:2px solid;padding-bottom:12px}header b,strong{font:600 24px Georgia;color:#a1432c}
h1,h2{font-family:"Songti SC",serif}h1{margin:20px 0 4px}h2{margin:24px 0 4px}p{margin:4px 0 18px}
table{width:100%;border-collapse:collapse}td{background:white;padding:12px 10px;font-size:14px;border-top:1px solid #c9c4bc}strong{display:block;margin:4px 0}
nav{position:sticky;top:0;background:#f7f5f0;padding:12px 0;border-bottom:1px solid #b8b5ae}
button,select{font:inherit;border:1px solid #9ca6b3;border-radius:5px;background:white;color:inherit;padding:8px;cursor:pointer}
button:disabled{opacity:.4}select{flex:1;min-width:0}figure{margin:14px 0;padding:16px;background:white}
figcaption{font-weight:bold}figcaption b,small{font-size:14px;color:#525e70;font-weight:400}
figure div{overflow:auto;margin:9px 0}img{display:block;max-width:100%}body.zoom img{max-width:none}
@media(max-width:600px){body{font-size:14px}table{display:block;overflow-x:auto}td{white-space:nowrap}strong{font-size:19px}nav{gap:4px}}
</style>
<header><b>ScanLite</b>汇编语言课程项目　/　图像对照</header>
<h1>14 张课堂照片的文字识别结果</h1>
<p>每张照片固定一处选区，五种处理方式共用同一份抄录。下表按全部 %d 个参考字符计算错误率，包含同一页的两次拍摄（10、11）。选区以外的文字和图形没有计分。</p>
<table><tr>%s</tr></table>
<nav><button id="prev">上一张</button><select aria-label="选择照片">%s</select><button id="next">下一张</button>
<button id="zoom">原尺寸</button></nav>
%s
<p>识别使用本机 Apple Vision，关闭语言纠错。编辑距离是将识别结果改成抄录文字所需的最少插入、删除和替换次数。计算前统一字符宽度等兼容形式并去除空白，保留标点。图中只展示选区，处理使用原始分辨率的整张照片。</p>
<script>
const sel=document.querySelector('select'),pages=[...document.querySelectorAll('article')];
const get=id=>document.getElementById(id);
function show(n){sel.selectedIndex=n;pages.forEach((p,i)=>p.hidden=i!==n);
get("prev").disabled=n===0;get("next").disabled=n===pages.length-1}
sel.onchange=()=>show(sel.selectedIndex);
get("next").onclick=()=>show(sel.selectedIndex+1);get("prev").onclick=()=>show(sel.selectedIndex-1);
get("zoom").onclick=e=>e.target.textContent=document.body.classList.toggle("zoom")?"适应宽度":"原尺寸";
show(7);
</script></html>"""
for token, value in [("%d", str(total)), ("%s", rates), ("%s", buttons), ("%s", "".join(rows))]:
    out = out.replace(token, value, 1)
Path(sys.argv[2]).write_text(out)
