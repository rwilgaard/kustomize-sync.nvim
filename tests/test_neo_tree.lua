local H = dofile("tests/helpers.lua")
local ks = require("kustomize-sync")
local neo_tree = require("kustomize-sync.integrations.neo-tree")

local eq = MiniTest.expect.equality
local T = MiniTest.new_set({ hooks = H.hooks })

-- Swap the three public handlers for recorders, run `fn`, and wait out the
-- debounce. Returns every call, in order.
local function record(fn)
  local calls = {}
  local saved = {
    handle_change = ks.handle_change,
    handle_move = ks.handle_move,
    batch_handle_changes = ks.batch_handle_changes,
  }
  for name in pairs(saved) do
    ks[name] = function(...) table.insert(calls, { name, ... }) end
  end
  local ok, err = pcall(function()
    fn()
    vim.wait(neo_tree.DEBOUNCE_MS * 5, function() return #calls > 0 end, 10)
    -- Long enough for a second flush to show up if there were one.
    vim.wait(neo_tree.DEBOUNCE_MS * 2)
  end)
  for name, f in pairs(saved) do ks[name] = f end
  assert(ok, err)
  return calls
end

-- Pasting several files in neo-tree fires FILE_ADDED once per file, each in a
-- tick of its own. Handled one at a time, that stacked a y/n prompt per file
-- on top of each other.
T["events fired across ticks make one batch"] = function()
  local calls = record(function()
    neo_tree.queue_change({ op = "add", filepath = "/p/a.yaml" })
    vim.wait(10)
    neo_tree.queue_change({ op = "add", filepath = "/p/b.yaml" })
    vim.wait(10)
    neo_tree.queue_change({ op = "move", src = "/p/c.yaml", dest = "/p/d.yaml" })
  end)
  eq(#calls, 1)
  eq(calls[1][1], "batch_handle_changes")
  eq(calls[1][2], {
    { op = "add", filepath = "/p/a.yaml" },
    { op = "add", filepath = "/p/b.yaml" },
    { op = "move", src = "/p/c.yaml", dest = "/p/d.yaml" },
  })
end

T["one event keeps its own prompt"] = function()
  local refresh = function() end
  local calls = record(function()
    neo_tree.queue_change({ op = "remove", filepath = "/p/a.yaml" }, refresh)
  end)
  eq(calls, { { "handle_change", "remove", "/p/a.yaml", refresh } })

  calls = record(function()
    neo_tree.queue_change({ op = "move", src = "/p/a.yaml", dest = "/p/b.yaml" }, refresh)
  end)
  eq(calls, { { "handle_move", "/p/a.yaml", "/p/b.yaml", refresh } })
end

return T
