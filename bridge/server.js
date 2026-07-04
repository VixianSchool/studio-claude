#!/usr/bin/env node
// Bridge between the ClaudeChat Studio plugin and Claude Code.
// POST /chat {message} -> starts `claude -p` in the repo; GET /poll -> job status.
// Run with: node bridge/server.js [/path/to/your/game/repo]

const http = require("http");
const { spawn } = require("child_process");
const path = require("path");

const PORT = 34875;
const REPO = path.resolve(process.argv[2] || process.cwd());

let job = null; // { id, status: "running"|"done"|"error", result }
let jobCounter = 0;
let hasSession = false; // becomes true after the first completed run; enables --continue

function startJob(prompt) {
	jobCounter += 1;
	const id = jobCounter;
	job = { id, status: "running", result: "" };

	const args = ["-p", prompt, "--output-format", "json", "--permission-mode", "acceptEdits"];
	if (hasSession) args.push("--continue");

	const proc = spawn("claude", args, { cwd: REPO });
	let out = "";
	let err = "";
	proc.stdout.on("data", (d) => (out += d));
	proc.stderr.on("data", (d) => (err += d));
	proc.on("close", (code) => {
		if (!job || job.id !== id) return;
		if (code === 0) {
			try {
				job.result = JSON.parse(out).result || out;
			} catch {
				job.result = out;
			}
			job.status = "done";
			hasSession = true;
		} else {
			job.result = (err || out || "claude exited with code " + code).slice(-2000);
			job.status = "error";
		}
	});
	proc.on("error", (e) => {
		job.status = "error";
		job.result = "failed to start claude: " + e.message;
	});
	return id;
}

function readBody(req) {
	return new Promise((resolve) => {
		let body = "";
		req.on("data", (d) => (body += d));
		req.on("end", () => resolve(body));
	});
}

function send(res, code, obj) {
	res.writeHead(code, { "Content-Type": "application/json" });
	res.end(JSON.stringify(obj));
}

http
	.createServer(async (req, res) => {
		if (req.method === "POST" && req.url === "/chat") {
			if (job && job.status === "running") {
				return send(res, 409, { error: "a request is already running" });
			}
			let message;
			try {
				message = JSON.parse(await readBody(req)).message;
			} catch {}
			if (!message) return send(res, 400, { error: "missing message" });
			return send(res, 200, { id: startJob(message) });
		}
		if (req.method === "GET" && req.url === "/poll") {
			return send(res, 200, job || { status: "idle" });
		}
		if (req.method === "POST" && req.url === "/reset") {
			hasSession = false;
			job = null;
			return send(res, 200, { ok: true });
		}
		send(res, 404, { error: "not found" });
	})
	.listen(PORT, "127.0.0.1", () => {
		console.log(`ClaudeChat bridge on http://127.0.0.1:${PORT}, repo: ${REPO}`);
	});
