// Genera sources/gold/initialize.sql, eseguito dal connettore DuckDB di Evidence prima di ogni query
// della sorgente `gold`. DuckDB (API Node) non ha getenv(): il percorso delle tabelle gold arriva quindi
// da qui, letto dalle variabili d'ambiente.
//
//   GOLD_DATA_PATH  cartella dei Parquet gold. Default: ../data/gold (relativo a dashboard/).
//                   In produzione, per esempio: r2://<bucket>/gold
//   R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY
//                   solo se GOLD_DATA_PATH inizia con r2:// o s3:// (secret DuckDB di tipo R2).
//
// Il file generato è in .gitignore: può contenere credenziali (solo nel runner CI), non va mai committato.
import { writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const dashboardDir = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const raw = (process.env.GOLD_DATA_PATH || '../data/gold').replace(/\/+$/, '');
const isRemote = /^(r2|s3|https?):\/\//.test(raw);
const goldPath = isRemote ? raw : resolve(dashboardDir, raw);
const q = (s) => `'${String(s).replace(/'/g, "''")}'`;

const lines = [
	'-- File generato da scripts/configure-gold-source.mjs: non modificare, non committare.',
	`SET VARIABLE gold_path = ${q(goldPath)};`
];

if (/^(r2|s3):\/\//.test(goldPath)) {
	const { R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY } = process.env;
	if (!R2_ACCOUNT_ID || !R2_ACCESS_KEY_ID || !R2_SECRET_ACCESS_KEY) {
		console.error('GOLD_DATA_PATH remoto: servono R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY.');
		process.exit(1);
	}
	lines.push(
		'INSTALL httpfs;',
		'LOAD httpfs;',
		`CREATE OR REPLACE SECRET gold_r2 (TYPE r2, KEY_ID ${q(R2_ACCESS_KEY_ID)}, SECRET ${q(R2_SECRET_ACCESS_KEY)}, ACCOUNT_ID ${q(R2_ACCOUNT_ID)});`
	);
}

writeFileSync(resolve(dashboardDir, 'sources/gold/initialize.sql'), lines.join('\n') + '\n');
console.log(`Sorgente gold: ${isRemote ? goldPath : raw + ' -> ' + goldPath}`);
