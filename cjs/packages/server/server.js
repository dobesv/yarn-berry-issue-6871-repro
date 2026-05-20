const {greeting} = require('lib');

console.log(`[server] started; lib says: ${greeting}`);

setInterval(() => {}, 1 << 30);
