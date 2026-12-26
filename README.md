# Proofkit

A pytest-like test suite for any Luau project, run from the command line with [Lune](https://github.com/lune-org/lune). Use it for any code: shops, saves, UI logic, tools. It needs no Roblox; fakes for testing Roblox code without opening Studio, and a fake network for multiplayer code, are extras you use only if you want them. Tested with Lune 0.11.1.

## Add it to a project

You need Lune on your PATH, or in your project's `rokit.toml` / `aftman.toml`. From a copy of this repository:

    lune run <path to this folder>/install -- <path to your project>
    cd <path to your project>
    lune run test

The installer copies `src/` and `studio/` into `tools/proofkit/`, adds a `proofkit` alias to `.luaurc`, and creates `.lune/test.luau` and an example test if you have none. Run it again to update; it leaves your tests alone. A `.luaurc` with comments has to be edited by hand.

Add `--github` to also write `.github/workflows/proofkit.yml`, which runs your tests on every push and pull request. It never overwrites that file. On GitHub, failures also show on the line they came from.

### With Wally (once published)

Proofkit is not published to Wally yet. Once it is, it takes two commands, because Wally's link files don't work under Lune:

    wally install
    lune run Packages/_Index/chamarwilliams_proofkit@0.5.0/proofkit/install -- .

Studio code requires the package as usual and gets the live test runner.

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

## Work on proofkit itself

    lune run test

## License

[MIT](LICENSE)
