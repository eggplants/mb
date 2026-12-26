"use strict";

const fs = require("node:fs");
const https = require("node:https");
const os = require("node:os");
const path = require("node:path");

const host = "bw.egpl.dev";
const dir = path.join(os.homedir(), ".config", "bw-mtls");

let cert;
let key;
try {
  cert = fs.readFileSync(path.join(dir, "cert.pem"));
  key = fs.readFileSync(path.join(dir, "key.pem"));
} catch {}

if (cert && key) {
  class ClientCertAgent extends https.Agent {
    createConnection(options, callback) {
      const name = options.servername || options.host;
      return super.createConnection(name === host ? { ...options, cert, key } : options, callback);
    }
  }
  https.globalAgent = new ClientCertAgent({ keepAlive: true });
}
