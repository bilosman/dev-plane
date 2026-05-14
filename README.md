# DevPlane

DevPlane is a local development process manager built with **Elixir**, **Phoenix
LiveView**, and **OTP**. It gives you a browser dashboard for turning local
commands into editable cards, starting and stopping those programs, and watching
their logs in real time.

It is meant for the everyday mess around local development: a backend server,
asset watcher, Redis, Docker Compose service, one-off static site, or any other
long-running command you keep restarting from terminal tabs.

![DevPlane dashboard](media/dashboard.png)

## Features

- Create, edit, remove, start, stop, and restart command cards from one UI.
- Track running OS processes with PIDs, start times, and live status updates.
- Stream stdout/stderr from launched commands into a shared LiveView log panel.
- Stop owned processes cleanly with `TERM`, with a fallback shutdown path.
- Persist command cards locally without needing a database.
- Parse commands into executable/argument lists instead of passing raw input to a shell.
- Ship with a small fictional frontend site that can be launched as a card.
- Include ExUnit tests for validation, persistence, and process lifecycle behavior.

## Screenshots

### Dashboard

The main dashboard shows command cards, running/stopped counts, process state,
and live logs.

![Dashboard with running command card](media/dashboard.png)

### Editing A Card

Every card can be edited in place. Name, command, and working directory are all
configurable.

![Editing a command card](media/edit-card.png)

### Server Card

The default `server` card runs a Python static file server so you can quickly
inspect the project directory at `localhost:8899`.

![Python static server directory listing](media/server-directory.png)

### Frontend Card

The default `frontend` card launches the included Forgefront demo site at
`localhost:5173`.

![Forgefront demo website](media/forgefront-site.png)

## How It Works

DevPlane keeps OS process control in one supervised GenServer:

- `DevPlane.ProcessManager` owns command cards, launched ports, PIDs, logs, and lifecycle events.
- `DevPlane.Services` validates card input and parses commands into executable/argument lists.
- `DevPlane.ServiceStore` saves cards to a local JSON file.
- `DevPlaneWeb.DashboardLive` renders the UI and delegates process operations to the manager.
- Phoenix PubSub broadcasts process changes so connected LiveView sessions stay in sync.

The browser never directly launches a shell command. It sends card names and form
fields to the server, and the server validates the command before starting an OS
process.

## Getting Started

### Requirements

- Elixir `~> 1.14`
- Erlang/OTP compatible with your Elixir version
- Node.js for the example frontend card
- Optional: Docker, Redis, or any tools you want to launch as cards

### Install

```bash
mix setup
```

### Run DevPlane

```bash
mix phx.server
```

Then open:

```text
http://localhost:4000
```

### Run The Example Frontend

The default `frontend` card runs:

```bash
npm run dev
```

from the `assets/` directory. That starts the example **Forgefront** website at:

```text
http://localhost:5173
```

You can also run it manually:

```bash
npm --prefix assets run dev
```

## Using Command Cards

A card has three fields:

- `Card name`: the label shown in the dashboard
- `Command`: the local program to start
- `Working directory`: where the command should run

Example cards:

```text
Name: server
Command: python3 -m http.server 8899
Working directory: .
```

Open `http://localhost:8899` to view the directory listing served by that card.

```text
Name: redis
Command: redis-server
Working directory: .
```

```text
Name: frontend
Command: npm run dev
Working directory: assets
```

Open `http://localhost:5173` to view the Forgefront demo website served by that
card.

If a command starts successfully, DevPlane shows its PID, updates the running
count, and streams output into the log panel. Stopping a card terminates the
process DevPlane launched.

## Local Data And Safety

User-created cards are saved to:

```text
priv/services.json
```

That file is intentionally ignored by git because it can contain private
commands or absolute paths from your machine. A safe example lives at:

```text
priv/services.example.json
```

Optional environment variables are listed in:

```text
.env.example
```

Phoenix does not load `.env` files automatically. Export those variables in your
shell or use your preferred local environment loader.

## Tests

Run the test suite:

```bash
mix test
```

Current coverage focuses on:

- command validation
- card persistence
- adding, editing, and removing cards
- starting and stopping real OS processes
- preventing edits while a card is running

## Documentation

Generate HTML docs with ExDoc:

```bash
mix docs
```

Then open:

```text
doc/index.html
```

You can also inspect docs from IEx:

```bash
iex -S mix
```

```elixir
h DevPlane.ProcessManager
h DevPlane.Services
h DevPlane.ServiceStore
```

## Project Structure

```text
assets/                  Frontend assets and the example Forgefront site
config/                  Phoenix and runtime configuration
lib/dev_plane/           Command-card validation, persistence, and process management
lib/dev_plane_web/       Phoenix endpoint, router, layouts, and LiveView dashboard
priv/services.example.json
test/                    ExUnit tests
```

## Notes

DevPlane is a local development tool. It is designed to manage commands you
choose to run on your own machine, not to expose remote command execution.
Keep it bound to localhost unless you intentionally add authentication and a
stronger permission model.
