'use strict';
// The repository keeps this project in native/family-ios. The standalone
// review archive can also be unpacked beside a matching web checkout.
const fs = require('node:fs');
const path = require('node:path');
const repo = path.resolve(__dirname, '../../..');
const standalone = path.resolve(__dirname, '../../sona-studio-web');
module.exports = process.env.SONA_STUDIO_WEB
    ? path.resolve(process.env.SONA_STUDIO_WEB)
    : fs.existsSync(path.join(repo, 'public/studio-catalog.json')) ? repo : standalone;
