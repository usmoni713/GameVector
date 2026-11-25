// MCP bridge: speaks MCP stdio with @npgamedev/godot-mcp-server, which
// connects to the Godot editor plugin (godot_mcp_toolkit, port 6550+).
// Usage:
//   node mcp_bridge.js list
//   node mcp_bridge.js call <toolName> [jsonArgsString]
//   node mcp_bridge.js callv <toolName> <jsonArgsFile>
const { spawn } = require('child_process');
const fs = require('fs');

const mode = process.argv[2] || 'list';
let toolName = null, toolArgs = {};
if (mode === 'call' || mode === 'callv') {
  toolName = process.argv[3];
  if (mode === 'call') toolArgs = process.argv[4] ? JSON.parse(process.argv[4]) : {};
  else toolArgs = JSON.parse(fs.readFileSync(process.argv[4], 'utf8'));
}

const child = spawn('cmd', ['/c', 'npx', '-y', '@npgamedev/godot-mcp-server@latest'], {
  env: { ...process.env, GODOT_MCP_CONFIG_VERSION: '1' },
  stdio: ['pipe', 'pipe', 'pipe'],
  cwd: 'D:/Товер_Дефенс/товер-дефенс',
});
child.stderr.on('data', d => process.stderr.write('[srv] ' + d));

let buf = '';
child.stdout.on('data', d => {
  buf += d.toString();
  let i;
  while ((i = buf.indexOf('\n')) >= 0) {
    const line = buf.slice(0, i).trim();
    buf = buf.slice(i + 1);
    if (line) handle(JSON.parse(line));
  }
});

function handle(msg) {
  if (msg.id === 1) {
    child.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) + '\n');
    if (mode === 'list') {
      child.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'tools/list', id: 2 }) + '\n');
    } else {
      child.stdin.write(JSON.stringify({
        jsonrpc: '2.0', method: 'tools/call', id: 3,
        params: { name: toolName, arguments: toolArgs },
      }) + '\n');
    }
    return;
  }
  if (msg.id === 2) {
    const tools = (msg.result && msg.result.tools) || [];
    for (const t of tools) console.log(t.name + ' — ' + (t.description || '').split('\n')[0].slice(0, 110));
    done();
  } else if (msg.id === 3) {
    if (msg.error) { console.log('ERROR: ' + JSON.stringify(msg.error)); done(); return; }
    const content = (msg.result && msg.result.content) || [];
    for (const c of content) {
      if (c.type === 'text') console.log(c.text);
      else console.log('[' + c.type + ' content omitted]');
    }
    done();
  }
}

function done() {
  try { child.kill(); } catch (e) {}
  process.exit(0);
}
setTimeout(() => { console.log('TIMEOUT: no MCP response'); done(); }, 60000);
