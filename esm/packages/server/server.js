import {greeting} from 'lib';

console.log(`[server] started; lib says: ${greeting}`);

// Keep the process alive so `node --watch` has something to restart.
setInterval(() => {}, 1 << 30);
