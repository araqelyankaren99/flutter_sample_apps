const http = require('http');
const sockjs = require('sockjs');
const printAddresses = require('./print_addresses');

const port = Number(process.argv[2] ?? 8081);
const prefix = '/location';
const clients = new Set();

const service = sockjs.createServer({ log: () => {} });

service.on('connection', (conn) => {
  clients.add(conn);
  console.log(`[${conn.id}] connected from ${conn.remoteAddress} (${clients.size} online)`);

  conn.on('data', (message) => {
    console.log(`[${conn.id}] -> ${message}`);
    for (const client of clients) {
      if (client !== conn) {
        client.write(message);
      }
    }
  });

  conn.on('close', () => {
    clients.delete(conn);
    console.log(`[${conn.id}] disconnected (${clients.size} online)`);
  });
});

const server = http.createServer();
service.installHandlers(server, { prefix });
server.listen(port, '0.0.0.0', () => {
  console.log(`SockJS server listening on http://0.0.0.0:${port}${prefix}`);
  printAddresses('http', port, prefix);
});
