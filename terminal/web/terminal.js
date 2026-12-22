'use strict';
const bridge = message => window.webkit.messageHandlers.terminal.postMessage(message);
const term = new Terminal({fontFamily:'Menlo, Monaco, monospace',fontSize:16,
  cursorBlink:false,cursorStyle:'block',scrollback:10000,macOptionIsMeta:true,
  screenReaderMode:false,theme:{background:'#fafafa',foreground:'#202124',cursor:'#999d55',
    selectionBackground:'#cbd7ef',black:'#202124',red:'#b42318',green:'#07813e',yellow:'#8b6500',
    blue:'#175cd3',magenta:'#a83dcc',cyan:'#007f87',white:'#eee',brightBlack:'#a8a8a8',
    brightRed:'#d92d20',brightGreen:'#12a150',brightYellow:'#b58105',brightBlue:'#397aef',
    brightMagenta:'#ce61e8',brightCyan:'#00a7b5',brightWhite:'#fff'}});
const fit = new FitAddon.FitAddon(); term.loadAddon(fit); term.open(document.getElementById('terminal'));
let ready=false, input=[], pending=false, serial=0;
const encode = bytes => { let text=''; for (const byte of bytes) text+=String.fromCharCode(byte); return btoa(text); };
function sendNext() { if (!pending && input.length) {pending=true; const item=input.shift();bridge({type:'input',id:item.id,data:item.data});} }
function queue(bytes) { for(let i=0;i<bytes.length;i+=16384) input.push({id:++serial,data:encode(bytes.subarray(i,i+16384))});sendNext(); }
term.onData(text=>queue(new TextEncoder().encode(text)));
term.onBinary(text=>queue(Uint8Array.from(text,c=>c.charCodeAt(0)&255)));
term.onResize(size=>{if(ready)bridge({type:'resize',cols:size.cols,rows:size.rows});});
window.inputAccepted = ()=>{pending=false;sendNext();};
window.receiveBase64 = (text,id)=>term.write(Uint8Array.from(atob(text),c=>c.charCodeAt(0)),()=>bridge({type:'ack',id}));
window.terminalPaste = text=>{term.paste(text);term.focus();};
window.terminalCopy = ()=>term.getSelection();
window.terminalSelectAll = ()=>term.selectAll();
window.terminalClear = ()=>term.clear();
window.terminalZoom = size=>{term.options.fontSize=size;fit.fit();};
window.terminalScreen = ()=>{const b=term.buffer.active;let s='';for(let i=0;i<b.length;i++)s+=b.getLine(i).translateToString(true)+'\n';return s;};
window.terminalGeometry = ()=>({cols:term.cols,rows:term.rows});
term.attachCustomKeyEventHandler(event=>{
  if(event.metaKey && ['c','v','a','k','=','+','-','0','n','t','w','q','[',']'].includes(event.key.toLowerCase())) return false;
  // C-/ and C-_ send 0x1F, undo in Emacs and Chezweb, as iTerm does;
  // xterm.js 5.5 sends nothing for them.
  if(event.ctrlKey && !event.altKey && !event.metaKey && (event.key==='/' || event.key==='_')){
    if(event.type==='keydown'){event.preventDefault();queue(Uint8Array.of(31));}
    return false;
  }
  return true;
});
new ResizeObserver(()=>{fit.fit();}).observe(document.getElementById('terminal'));
document.addEventListener('mousedown',()=>term.focus());
// Regression tab-start-without-frame: WebKit may defer animation frames
// in a newly tabbed view. Start the shell independently of drawing;
// ResizeObserver updates its dimensions when the tab becomes visible.
setTimeout(()=>{fit.fit();ready=true;bridge({type:'ready',cols:term.cols,rows:term.rows});term.focus();},0);
// Used by the app's integration test to exercise the same input/PTY bridge as typing.
window.terminalTestInput = text=>queue(new TextEncoder().encode(text));

term.onTitleChange(title=>{const match=/^CCLSH:(tab|xtab|ntab|ptab):[0-9]+$/.exec(title);if(match)bridge({type:'tab-action',action:match[1]});
  // (screen-reader) in cclsh: VoiceOver reads the terminal; arrows beep at the edges.
  const reader=/^CCLSH:screen-reader-(on|off):[0-9]+$/.exec(title);if(reader)term.options.screenReaderMode=reader[1]==='on';});
