# luautest (working name)

A pytest-like test runner for Luau, run from the command line with [Lune](https://github.com/lune-org/lune), plus fakes for testing Roblox game code without opening Studio. Tested with Lune 0.11.1.

## Add it to a project

You need Lune on your PATH (or in your project's `rokit.toml` / `aftman.toml`).

    lune run <path to this folder>/install -- <path to your project>
    cd <path to your project>
    lune run test

The installer copies `src/` and `studio/` into `tools/luautest/`, adds a `luautest` alias to `.luaurc`, and creates `.lune/test.luau` and an example test if you have none. Run it again to update; it leaves your tests alone. A `.luaurc` with comments has to be edited by hand.

## Write tests

Any file ending in `.spec.luau` under `tests/`, subfolders included:

```lua
local luautest = require("@luautest")
local expect = luautest.expect

return function(test)
	test("a sword costs 5", function()
		expect(5).toBe(5)
	end)

	test("trading", function(skip)
		skip("not built yet")
	end)
end
```

## Run them

    lune run test                      every test
    lune run test -- -k sword          tests whose "file > name" contains "sword"
    lune run test -- -v                also list passing tests
    lune run test -- other/folder      a different folder

Exit code: 0 all passed, 1 something failed, 2 nothing ran.

## What you can require

| Name | What it does |
|---|---|
| `expect(x)` | `toBe`, `toEqual`, `toBeTruthy`, `toBeFalsy`, `toBeAtMost`, `toBeNear`, `toContain` |
| `Clock.new()` | Fake `task` and `os`; time moves only on `clock:advance(seconds)` |
| `Signal.new(clock?)` | Stand-in for a Roblox event that counts its connections |
| `FakeInstance.new(class, properties)` | Stand-in Instance: attributes, children, `Destroy`. Call `FakeInstance.reset()` between tests |
| `source` | Run real game files, or single functions from them, with your own stand-ins |
| `modules.new(services, registered, defaults?)` | Stand-ins for `game` and `require(a.b.Name)` inside a loaded file |

```lua
local stubs = luautest.modules.new({}, { Prices = { Sword = 5 } })
local Shop = luautest.source.module("src/Shop.luau", stubs)
```

`modules` matches a `require` by the last name in its path, which suits instance requires, not string requires.

## Tests inside Studio

`studio/LiveTests.luau` runs tests against the running game. Sync `tools/luautest/studio` into your place (with Rojo, for example), then call it from a command or the server console:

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
