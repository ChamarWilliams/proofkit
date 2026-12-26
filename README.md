# luautest (working name)

A pytest-like test runner for Luau, run from the command line with [Lune](https://github.com/lune-org/lune), plus fakes for testing Roblox game code without opening Studio. Tested with Lune 0.11.1.

## Add it to a project

You need Lune on your PATH, or in your project's `rokit.toml` / `aftman.toml`. From a copy of this repository:

    lune run <path to this folder>/install -- <path to your project>
    cd <path to your project>
    lune run test

The installer copies `src/` and `studio/` into `tools/luautest/`, adds a `luautest` alias to `.luaurc`, and creates `.lune/test.luau` and an example test if you have none. Run it again to update; it leaves your tests alone. A `.luaurc` with comments has to be edited by hand.

Add `--github` to also write `.github/workflows/luautest.yml`, which runs your tests on every push and pull request. It never overwrites that file. On GitHub, failures also show on the line they came from.

### With Wally (once published)

luautest is not published to Wally yet. Once it is, it takes two commands, because Wally's link files don't work under Lune:

    wally install
    lune run Packages/_Index/chamarwilliams_luautest@0.5.0/luautest/install -- .

Studio code requires the package as usual and gets the live test runner.

## Write tests

Any file ending in `.spec.luau` under `tests/`, subfolders included:

```lua
local expect = require("@luautest").expect

return function(test)
	test.before(function(t) end) -- runs before and after each test in this file
	test.after(function(t) end)

	test("a thrown saber comes back", { timeout = 10 }, function(t)
		t.cleanup(function() end) -- runs even if the test fails; last added runs first
		expect(2 + 2).toBe(4)
		expect(5).never.toBe(6)
		expect(function()
			error("must be positive")
		end).toError("must be positive")
	end)

	test("trading", function(t)
		t.skip("not built yet")
	end)
end
```

A test runs after its whole file has loaded, in the order declared.

## Fixtures

A fixture is a named setup piece. A test gets it by using its name on `t`:

```lua
test.fixture("arena", function(t)
	local arena = {}
	t.cleanup(function() end)
	return arena
end)

test("the arena starts empty", function(t)
	expect(#t.arena).toBe(0)
end)
```

A fixture is built on first use, once per test, and may use other fixtures. It can't yield. Fixtures, `before` and `after` for every file go in `tests/shared.luau`, which returns `function(test)`; a file's own fixture wins over a shared one. `t.clock` is built in: a fresh fake clock.

## One test, many inputs

```lua
test.each("a sword costs {price} at level {level}", {
	{ level = 1, price = 5 },
	{ level = 10, price = 8 },
}, function(t, case)
	expect(case.price).toBeAtLeast(5)
end)
```

Each case is its own test. Use `{value}` in the name for a list of plain values.

## Fake network

`t.network` gives a pretend server and players. Their remotes look like Roblox's and are delivered on `t.clock`, so nothing really waits.

```lua
test("a parry reaches the server", function(t)
	local net = t.network({ { name = "Defender", ping = 150, jitter = 20, loss = 0.02 } })
	local defender = net:player("Defender")
	local heard = false
	net:server("Parry").OnServerEvent:Connect(function(player)
		heard = true
	end)
	defender:remote("Parry"):FireServer()
	t.clock:advance(0.5)
	expect(heard).toBe(true)
end)
```

- Server side: `OnServerEvent`, `FireClient`, `FireAllClients`. Player side: `FireServer`, `OnClientEvent`, `leave()`.
- `ping` (round trip) and `jitter` are in milliseconds, `loss` from 0 to 1. Or pick `profile = "stable"`, `"mobile"`, `"spiky"` (starts with a spike) or `"volatile"`.
- Remotes are reliable and ordered: a "lost" packet arrives one round trip late. `net:server(name, { unreliable = true })` can drop and reorder.
- Values are copied when sent, without functions or metatables. Fake Instances pass by reference.
- Unlike Roblox, an event with no listener yet is dropped, not queued.

A full example is in `examples/parry` (`lune run test -- examples`).

## Random input

```lua
test.random("damage is never negative", { runs = 200 }, function(t, random)
	expect(damage(random:any())).toBeAtLeast(0)
end)
```

`random` has `int`, `number`, `chance`, `pick`, `text`, `hostileNumber`, `any` and `mutate(valid)`. The seed comes from the test's name, so every run is the same. A failure prints it, and `--seed <n>` replays it for `random` and `t.network`.

## Checks

`toBe`, `toEqual`, `toBeTruthy`, `toBeFalsy`, `toBeNil`, `toBeAtMost`, `toBeAtLeast`, `toBeNear(value, tolerance)`, `toContain(text)`, `toError(text?)`. Put `never` before any of them to turn it around. A value of the wrong type, such as `toContain` on nil, always fails.

## Run them

    lune run test                      every test
    lune run test -- -k sword          tests whose "file > name" contains "sword"
    lune run test -- -v                also list passing tests
    lune run test -- other/folder      a different folder
    lune run test -- --timeout 10      time limit per test, in seconds (default 5)
    lune run test -- --isolate         each spec file in its own process
    lune run test -- --seed 123        replay a random or network failure

Exit code: 0 all passed, 1 something failed, 2 nothing ran.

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
local stubs = luautest.modules.new({}, { Prices = { Sword = 5 } })
local Shop = luautest.source.module("src/Shop.luau", stubs)
```

`modules` matches a `require` by the last name in its path, which suits instance requires, not string requires.

## Tests inside Studio

`studio/LiveTests.luau` runs tests against the running game. Sync `tools/luautest/studio` into your place (with Rojo, for example), or require it as a Wally package, then call it from a command or the server console:

```lua
local LiveTests = require(path.to.LiveTests)
print(LiveTests.run(folderOfTestModules, {
	filter = "combat",
	setup = function(t, onCleanup)
		t.spawnDummy = function() ... end -- your game's helpers
	end,
}))
```

Each ModuleScript returns `function(test) test("name", function(t) t.expect(ok, "why") end) end`. `t` also has `skip` and `waitFor`. It refuses to run outside Studio. It has only been tested with a stand-in for Studio, not in Studio itself.

## Work on luautest itself

    lune run test

## License

None chosen yet. Until there is one, other people have no right to reuse this, so add a `LICENSE` file before sharing it.
