import { startNodeServer } from './node-server';

const port = Number(process.env.PORT ?? 3000);
const { port: listening } = await startNodeServer(port);

console.log(`API listening on http://localhost:${String(listening)}`);
console.log(`Swagger UI on http://localhost:${String(listening)}/docs`);
