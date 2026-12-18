# Server

The Knoflook Pond multiplayer server: [Colyseus](https://colyseus.io) 0.18 on Node.js, written in TypeScript.

Right now it only has `spike_room`, the Milestone 0 connection test (players as moving dots).
Real gameplay rooms and rules arrive in Milestones 4 and 5.

## Run (easiest)

Double-click **`start_server.bat`** in this folder. The first time it installs the packages.

## Run from a terminal

```
cd server
npm install
npm start
```

In PowerShell, if `npm` says running scripts is disabled, use `npm.cmd install` and `npm.cmd start`
or use Command Prompt (`cmd`) instead.

The server listens on `ws://localhost:2567` and restarts by itself when you save a file.
Stop it with **Ctrl+C**.

The first time, Windows may ask whether Node.js may use the network: allow it for **private** networks.

## Check types

```
npm run check
```
