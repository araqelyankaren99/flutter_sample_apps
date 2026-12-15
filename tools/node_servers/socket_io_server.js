const { Server } = require('socket.io');
const printAddresses = require('./print_addresses');

const port = Number(process.argv[2] ?? 3000);
const event = 'message';

const io = new Server(port, { cors: { origin: '*' } });
console.log(`Socket.IO server listening on http://0.0.0.0:${port}`);
printAddresses('http', port);

io.on('connection', (socket) => {
  const remote = socket.handshake.address;
  console.log(`[${socket.id}] connected from ${remote} (${io.engine.clientsCount} online)`);

  socket.on(event, (message) => {
    console.log(`[${socket.id}] -> ${message}`);
    socket.broadcast.emit(event, message);
  });

  socket.on('disconnect', (reason) => {
    console.log(`[${socket.id}] disconnected: ${reason} (${io.engine.clientsCount} online)`);
  });
});
