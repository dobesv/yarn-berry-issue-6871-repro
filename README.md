# Reproduction: yarnpkg/berry#6871

`node --watch` does not detect file changes in a Yarn PnP workspace that has at
least one peer dependency, because Yarn rewrites the resolved module path to
point inside `.yarn/__virtual__/...`, a path that does not exist on disk.

Both ESM and CommonJS resolution are affected.

## Layout

```
esm/   # workspace root with "type": "module"
cjs/   # workspace root with default (commonjs) resolution
run.sh # installs both, starts `node --watch`, edits packages/lib, reports
```

Each workspace has two packages:

- `packages/lib`   exports a `greeting` string; declares `left-pad` as a peer.
- `packages/server` imports `lib` and stays alive with `setInterval`.

## How to run

```sh
bash run.sh
```

This script does, for each variant:

1. `yarn install`
2. Prints the path that `require.resolve('lib')` returns from inside `server`.
3. Starts `packages/server/server.js` under `node --watch`.
4. Rewrites `packages/lib/index.js` once the server has printed `[server] started`.
5. Waits 3 seconds and counts how many times the server printed `[server] started`.
   - `2+`  → `node --watch` reacted ⇒ PASS.
   - `1`   → `node --watch` did not react ⇒ FAIL (bug reproduced).
6. Restores `packages/lib/index.js`.

`run.sh` exits non-zero if any variant fails.

## Observed output (Node 24.12.0, Yarn 4.9.2)

```
================================================================
  Variant: esm
================================================================
Resolved path for 'lib' inside the server workspace:
  /tmp/yarn-watch-repro/esm/.yarn/__virtual__/lib-virtual-92001ae753/1/packages/lib/index.js

node --watch output:
  [server] started; lib says: hello world v1

Server startup count: 1

================================================================
  Variant: cjs
================================================================
Resolved path for 'lib' inside the server workspace:
  /tmp/yarn-watch-repro/cjs/.yarn/__virtual__/lib-virtual-92001ae753/1/packages/lib/index.js

node --watch output:
  [server] started; lib says: hello world v1

Server startup count: 1

================================================================
  Summary
================================================================
  esm: FAIL (node --watch did NOT detect the change)
  cjs: FAIL (node --watch did NOT detect the change)
```

Note that `.yarn/__virtual__/lib-virtual-.../1/packages/lib/index.js` does not
exist on disk — PnP intercepts `fs` calls and rewrites that path to the real
location. `node --watch` walks the resolved paths and tries to watch the
virtual path, so the real file is never observed.

## Control: removing the peer dependency fixes it

To confirm the trigger is the peer dependency, in either `esm/` or `cjs/`:

```sh
# delete the "peerDependencies" block from packages/lib/package.json
# delete left-pad from packages/server/package.json
yarn install
bash ../run.sh
```

`require.resolve('lib')` then returns `packages/lib/index.js` directly (no
`.yarn/__virtual__/...` prefix) and `node --watch` restarts as expected.

## Environment

| Tool   | Version reported in the issue | Version used to verify here |
| ------ | ----------------------------- | --------------------------- |
| Node   | 24.4.1                        | 24.12.0                     |
| Yarn   | 4.9.2                         | 4.9.2                       |
