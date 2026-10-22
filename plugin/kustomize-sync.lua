if vim.g.loaded_kustomize_sync == 1 then
  return
end
vim.g.loaded_kustomize_sync = 1

-- Helper to get the context from current active window
local function get_current_buf_ctx()
  local path = vim.api.nvim_buf_get_name(0)
  if path == "" then
    vim.notify("No active file or buffer", vim.log.levels.WARN)
    return nil
  end
  -- An Oil buffer is named after the directory it shows, behind a scheme and
  -- with a trailing slash.
  path = path:gsub("^oil://", ""):gsub("(.)/+$", "%1")
  return {
    path = path,
    is_dir = vim.fn.isdirectory(path) == 1,
    refresh = function()
      vim.cmd("silent! edit")
    end,
  }
end

-- Bang writes without the confirm menu.
vim.api.nvim_create_user_command("KustomizeSync", function(args)
  local ctx = get_current_buf_ctx()
  if ctx then
    require("kustomize-sync").sync(ctx, args.bang and { confirm_sync = false } or nil)
  end
end, { bang = true })

vim.api.nvim_create_user_command("KustomizeInteractiveSync", function()
  local ctx = get_current_buf_ctx()
  if ctx then
    require("kustomize-sync").interactive_sync(ctx)
  end
end, {})

-- Bang discards the stored baseline, so the render becomes the new one.
vim.api.nvim_create_user_command("KustomizeBuild", function(args)
  local ctx = get_current_buf_ctx()
  if ctx then
    require("kustomize-sync").build(ctx, { reset_baseline = args.bang })
  end
end, { bang = true })
