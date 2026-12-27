# Proofkit

![License: MIT](https://img.shields.io/badge/License-MIT-green?style=for-the-badge)
![Luau](https://img.shields.io/badge/Luau-00A2FF?style=for-the-badge)
![Lune](https://img.shields.io/badge/Runs_on-Lune-5B4B8A?style=for-the-badge)

A test suite for Luau that runs from the terminal. It finds your tests, gives each one the setup it asks for, and tells you which line failed and why. Plain Luau needs nothing but [Lune](https://github.com/lune-org/lune). For Roblox code it adds stand-ins (a clock, events, instances, a fake network) so you can test game logic without opening Studio.

```lua
local expect = require("@proofkit").expect

return function(test)
	test("buying takes coins", function()
		local coins = 100
		coins -= 30
		expect(coins).toBe(70)
	end)
end
```

```text
$ lune run test
tests/shop.spec.luau: 1 run

1 passed, 0 failed in 0.00s
```

**[Full documentation](https://chamarwilliams.github.io/proofkit/)**: installation, guides and a reference for every function.

## Why Proofkit

- **Nothing to build.** Point it at a folder of tests. There is no Rojo project, place file or package manager step.
- **Test one piece of a real file.** `source` loads a game file, or a single function from it, with stand-ins you choose for `game` and `require`. You don't restructure the code first.
- **Time and lag under your control.** `t.clock` moves only when a test advances it, and the fake network gives each player their own ping, jitter and packet loss.
- **Repeatable random input.** `test.random` throws odd values at your code, and a failure prints the seed that replays it.
- **Stuck tests are named.** Every test has a time limit, and `--isolate` also kills a loop that never yields.

### How it compares

Other tools are the better pick for some jobs. This table comes from each project's own documentation, read in December 2026. These projects change, so check their pages.

| | Runs where | Pick it when | What to know |
| --- | --- | --- | --- |
| **Proofkit** | Lune | You want to test logic, plain or Roblox, with no build step | Roblox behaviour is stood in for, not real |
| [LuneTest](https://github.com/AustinBarikdar/LuneTest) | Lune, Roblox Studio or Roblox's servers | You need the real engine for some tests, a simulated client and server network with `RemoteFunction`, or fake DataStores | Its README describes one simulated player and no ping, jitter or packet loss. Needs Rojo, Lune and Wally, and calls itself early (0.x) |
| [Jest Lua](https://github.com/jsdotlua/jest-lua) | Inside Roblox | You want Jest's full feature set, including mocks and fake timers, inside the engine | Its README says it can't run under Lune yet |
| [frktest](https://github.com/itsfrank/frktest) | Lune and other standalone runtimes | You want a small assertion and suite library | No command line or test discovery |
| [TestEZ](https://github.com/Roblox/TestEZ) | Roblox, or Lemur in CI | You already have TestEZ tests | Archived on GitHub |

## How it fits together

```text
  tests/**/*.spec.luau                    your code
           |                                  |
           v                                  v
  +-------------------+          +--------------------------+
  | runner            |          | source + modules         |
  | finds, times and  |  <-----  | loads a file or function |
  | reports each test |          | with your stand-ins      |
  +---------+---------+          +--------------------------+
            |
            v
   t: fixtures, fake clock, cleanup     optional: fake network, fake Instances
```

## Quickstart

```bash
git clone https://github.com/ChamarWilliams/proofkit.git
lune run proofkit/install -- path/to/your/project
cd path/to/your/project
lune run test
```

You need Lune on your PATH, or in your project's `rokit.toml` / `aftman.toml`. Proofkit is tested with Lune 0.11.1 on Linux and Windows.

The installer copies `src/` and `studio/` into `tools/proofkit/`, adds a `proofkit` alias to `.luaurc`, and creates `.lune/test.luau` and an example test if you have none. Run it again to update; it leaves your tests alone. A `.luaurc` with comments has to be edited by hand.

Add `--github` to also write `.github/workflows/proofkit.yml`, which runs your tests on every push and pull request. It never overwrites that file. On GitHub, failures also show on the line they came from.

### With Wally (once published)

Proofkit is not published to Wally yet. Once it is, it takes two commands, because Wally's link files don't work under Lune:

    wally install
    lune run Packages/_Index/chamarwilliams_proofkit@0.5.0/proofkit/install -- .

Studio code requires the package as usual and gets the live test runner.

## What is in it

| Part | Where | What it gives you |
| --- | --- | --- |
| Runner and command line | `src/runner.luau` | Discovery, filters, time limits, isolation, exit codes |
| Tests and fixtures | `src/suite.luau`, `src/context.luau` | `test`, `test.each`, `test.random`, `t.name` setup |
| Checks | `src/expect.luau` | `expect` with line numbers and table differences |
| Roblox stand-ins | `src/source.luau`, `src/modules.luau`, `src/FakeInstance.luau`, `src/Signal.luau`, `src/Clock.luau` | Load game code outside Studio |
| Multiplayer | `src/network.luau` | Optional fake server and players |
| Inside Studio | `studio/LiveTests.luau` | Run tests against the running game |
| Examples | `examples/plain`, `examples/shop`, `examples/network` | Working tests to copy |

## Add a test

    lune run test -- --new shop

This creates `tests/shop.spec.luau`. A test is a name and a function:

```lua
local expect = require("@proofkit").expect

return function(test)
	test("buying takes coins", function()
		local coins = 100
		coins -= 30
		expect(coins).toBe(70)
	end)
end
```

Every file ending in `.spec.luau` under `tests/` is found on its own, subfolders included. `examples/plain` shows the basics, and `examples/shop` shows fixtures, many inputs and random input (`lune run test -- examples`).

## Setup, cleanup and skipping

```lua
local expect = require("@proofkit").expect

return function(test)
	test.before(function(t) end) -- runs before and after each test in this file
	test.after(function(t) end)

	test("loading a save", { timeout = 10 }, function(t)
		t.cleanup(function() end) -- runs even if the test fails; last added runs first
		expect(2 + 2).toBe(4)
		expect(5).never.toBe(6)
		expect(function()
			error("save is corrupt")
		end).toError("corrupt")
	end)

	test("cloud sync", function(t)
		t.skip("not built yet")
	end)
end
```

A test runs after its whole file has loaded, in the order declared.

## Fixtures

A fixture is a named setup piece. A test gets it by using its name on `t`:

```lua
test.fixture("basket", function(t)
	local basket = {}
	t.cleanup(function() end)
	return basket
end)

test("a new basket is empty", function(t)
	expect(#t.basket).toBe(0)
end)
```

A fixture is built on first use, once per test, and may use other fixtures. It can't yield. Fixtures, `before` and `after` for every file go in `tests/shared.luau`, which returns `function(test)`; a file's own fixture wins over a shared one. `t.clock` is built in: a fresh fake clock.

## One test, many inputs

```lua
test.each("{count} apples cost {price}", {
	{ count = 1, price = 5 },
	{ count = 10, price = 45 },
}, function(t, case)
	expect(case.price).toBeAtMost(case.count * 5)
end)
```

Each case is its own test. Use `{value}` in the name for a list of plain values.

## Random input

```lua
test.random("a length is never negative", { runs = 200 }, function(t, random)
	expect(#random:text()).toBeAtLeast(0)
end)
```

`random` has `int`, `number`, `chance`, `pick`, `text`, `hostileNumber`, `any` and `mutate(valid)`. The seed comes from the test's name, so every run is the same. A failure prints it, and `--seed <n>` replays it, for `random` and the fake network.

## Checks

`toBe`, `toEqual`, `toBeTruthy`, `toBeFalsy`, `toBeNil`, `toBeAtMost`, `toBeAtLeast`, `toBeNear(value, tolerance)`, `toContain(text)`, `toError(text?)`. Put `never` before any of them to turn it around. A value of the wrong type, such as `toContain` on nil, always fails.

## Multiplayer (optional)

Only needed for code that talks over the network, and loaded only if a spec requires it. `network.new` gives a pretend server and players. Their remotes look like Roblox's and are delivered on `t.clock`, so nothing really waits.

```lua
local network = require("@proofkit/network")

test("a chat message reaches the server", function(t)
	local net = network.new(t, { { name = "Alex", ping = 150, jitter = 20, loss = 0.02 } })
	local alex = net:player("Alex")
	local heard = false
	net:server("Chat").OnServerEvent:Connect(function(player)
		heard = true
	end)
	alex:remote("Chat"):FireServer()
	t.clock:advance(0.5)
	expect(heard).toBe(true)
end)
```

- Server side: `OnServerEvent`, `FireClient`, `FireAllClients`. Player side: `FireServer`, `OnClientEvent`, `leave()`.
- `ping` (round trip) and `jitter` are in milliseconds, `loss` from 0 to 1. Or pick `profile = "stable"`, `"mobile"`, `"spiky"` (starts with a spike) or `"volatile"`.
- Remotes are reliable and ordered: a "lost" packet arrives one round trip late. `net:server(name, { unreliable = true })` can drop and reorder.
- Values are copied when sent, without functions or metatables. Fake Instances pass by reference.
- Unlike Roblox, an event with no listener yet is dropped, not queued.

`examples/network` checks that a timed confirmation still works for a player with a high ping.

## Run them

    lune run test                      every test
    lune run test -- --new shop        create tests/shop.spec.luau
    lune run test -- -k apple          tests whose "file > name" contains "apple"
    lune run test -- -v                also list passing tests
    lune run test -- other/folder      a different folder
    lune run test -- --timeout 10      time limit per test, in seconds (default 5)
    lune run test -- --isolate         each spec file in its own process
    lune run test -- --seed 123        replay a random or network failure

Exit code: 0 all passed, 1 something failed, 2 nothing ran. Code under test that calls `process.exit` ends a normal run with its own code, even after failures; `--isolate` catches that.

A test that waits too long is stopped and reported. A loop that never yields can't be stopped from inside Lune; `--isolate` kills its process, names it and lists the file's other tests as not run.

## What you can require

| Name | What it does |
|---|---|
| `expect(x)` | The checks above |
| `Clock.new()` | Fake `task` and `os`; time moves only on `clock:advance(seconds)` |
| `Signal.new(clock?)` | Stand-in for a Roblox event; calls listeners in the order they connected |
| `FakeInstance.new(class, properties)` | Stand-in Instance: attributes, children, `Destroy`. Call `FakeInstance.reset()` between tests |
| `source` | Run real game files, or single functions from them, with your own stand-ins |
| `modules.new(services, registered, defaults?)` | Stand-ins for `game` and `require(a.b.Name)` inside a loaded file |

```lua
local stubs = proofkit.modules.new({}, { Prices = { apple = 5 } })
local Shop = proofkit.source.module("src/Shop.luau", stubs)
```

`modules` matches a `require` by the last name in its path, which suits instance requires, not string requires.

## Tests inside Studio

`studio/LiveTests.luau` runs tests against the running game. Sync `tools/proofkit/studio` into your place (with Rojo, for example), or require it as a Wally package, then call it from a command or the server console:

```lua
local LiveTests = require(path.to.LiveTests)
print(LiveTests.run(folderOfTestModules, {
	filter = "shop",
	setup = function(t, onCleanup)
		t.openShop = function() ... end -- your game's helpers
	end,
}))
```

Each ModuleScript returns `function(test) test("name", function(t) t.expect(ok, "why") end) end`. `t` also has `skip` and `waitFor`. It refuses to run outside Studio. It has only been tested with a stand-in for Studio, not in Studio itself.

## Limits

- Stand-ins are not the engine: no physics, rendering or input.
- The fake network has no `RemoteFunction`, and there are no mocks or snapshots.
- `modules` handles instance-style `require`, not string requires, inside a loaded file.
- Studio live tests have only been tried against a stand-in for Studio.
- Not published to Wally yet.

## Work on Proofkit itself

    lune run test

## License

[MIT](LICENSE)
