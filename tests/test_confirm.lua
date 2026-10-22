local H = dofile("tests/helpers.lua")
local sync = require("kustomize-sync.sync")

local eq = MiniTest.expect.equality
local T = MiniTest.new_set({ hooks = H.hooks })

local function keys(input)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(input, true, false, true), "x", false)
end

-- One file to add and one entry to drop.
local function drifted()
  return H.project({
    "a.yaml", "b.yaml",
    ["kustomization.yaml"] = H.kustomization({ "a.yaml", "gone.yaml" }),
  })
end

-- Run the public sync from a window on the kustomization, as the command
-- does. Returns that window and a count of ctx.refresh calls.
local function start(root, opts)
  vim.cmd("edit " .. vim.fn.fnameescape(root .. "/kustomization.yaml"))
  local win, refreshed = vim.api.nvim_get_current_win(), { n = 0 }
  local ctx = H.ctx(root)
  ctx.refresh = function() refreshed.n = refreshed.n + 1 end
  require("kustomize-sync").sync(ctx, opts)
  return win, refreshed
end

-- What runs after the menu closes is scheduled.
local function closed(refreshed)
  assert(vim.wait(1000, function() return refreshed.n > 0 end, 10), "sync never finished")
end

T["plan"] = MiniTest.new_set()

T["plan"]["names the changes and writes none of them"] = function()
  local root = drifted()
  local file = root .. "/kustomization.yaml"
  local plan = sync.plan(H.ctx(root))
  eq(plan, {
    changes = {
      { op = "add", name = "b.yaml", kustomize_file = file },
      { op = "remove", name = "gone.yaml", kustomize_file = file },
    },
  })
  eq(H.listed(root), { "a.yaml", "gone.yaml" })
end

T["plan"]["says which kustomization it had to create"] = function()
  if vim.fn.executable("kustomize") ~= 1 then MiniTest.skip("kustomize is not installed") end
  local root = H.project({ "a.yaml" })
  eq(sync.plan(H.ctx(root)).created, root .. "/kustomization.yaml")
end

T["sync"] = MiniTest.new_set()

T["sync"]["shows the changes and writes nothing until confirmed"] = function()
  local root = drifted()
  local win, refreshed = start(root)
  eq(vim.api.nvim_get_current_win() ~= win, true)
  eq(vim.api.nvim_buf_get_lines(0, 0, -1, false), { "[x] + b.yaml", "[x] - gone.yaml" })
  eq(H.listed(root), { "a.yaml", "gone.yaml" })

  keys("<CR>")
  closed(refreshed)
  eq(H.listed(root), { "a.yaml", "b.yaml" })
  eq(H.messages, { "Kustomization synced" })
  eq(vim.api.nvim_get_current_win(), win)
end

T["sync"]["leaves out what was unticked"] = function()
  local root = drifted()
  local _, refreshed = start(root)
  keys("j<Space><CR>")
  closed(refreshed)
  eq(H.listed(root), { "a.yaml", "b.yaml", "gone.yaml" })
end

T["sync"]["writes nothing when the menu is closed"] = function()
  local root = drifted()
  local _, refreshed = start(root)
  keys("q")
  closed(refreshed)
  eq(H.listed(root), { "a.yaml", "gone.yaml" })
  eq(H.messages, {})
end

T["sync"]["writes nothing when everything was unticked"] = function()
  local root = drifted()
  local _, refreshed = start(root)
  keys("<Space>j<Space><CR>")
  closed(refreshed)
  eq(H.listed(root), { "a.yaml", "gone.yaml" })
  eq(H.messages, {})
end

T["sync"]["does not ask when there is nothing to change"] = function()
  local root = H.project({ "a.yaml", ["kustomization.yaml"] = H.kustomization({ "a.yaml" }) })
  local win = start(root)
  eq(vim.api.nvim_get_current_win(), win)
  eq(H.messages, { "Kustomization already in sync" })
end

T["sync"]["does not ask with confirm_sync off"] = function()
  local root = drifted()
  local win = start(root, { confirm_sync = false })
  eq(vim.api.nvim_get_current_win(), win)
  eq(H.listed(root), { "a.yaml", "b.yaml" })
end

T["sync"]["does not ask under :KustomizeSync!"] = function()
  local root = drifted()
  vim.cmd("runtime plugin/kustomize-sync.lua")
  vim.cmd("edit " .. vim.fn.fnameescape(root .. "/kustomization.yaml"))
  vim.cmd("KustomizeSync!")
  eq(H.listed(root), { "a.yaml", "b.yaml" })
end

return T
