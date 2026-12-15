const os = require('os');

// Prints every IPv4 address the server is reachable on, to use as the app's URL.
module.exports = function printAddresses(scheme, port, path = '') {
  for (const [name, addresses] of Object.entries(os.networkInterfaces())) {
    for (const address of addresses ?? []) {
      if (address.family === 'IPv4') {
        console.log(`  ${name}: ${scheme}://${address.address}:${port}${path}`);
      }
    }
  }
};
