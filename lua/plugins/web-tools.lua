local function run_package_info(action_name)
  return function()
    require("package-info")[action_name]()
  end
end

return {
  {
    "folke/which-key.nvim",
    opts = {
      spec = {
        { "<leader>j", group = "package.json", icon = { icon = " ", color = "green" } },
        { "<leader>o", group = "open", icon = { icon = " ", color = "azure" } },
      },
    },
  },

  {
    "dmmulroy/ts-error-translator.nvim",
    ft = { "typescript", "typescriptreact", "javascript", "javascriptreact" },
    opts = {},
  },

  {
    "dmmulroy/tsc.nvim",
    cmd = "TSC",
    opts = { auto_open_qflist = true, use_trouble_qflist = true },
    keys = {
      { "<leader>cT", "<cmd>TSC<cr>", desc = "Type-Check Project" },
    },
  },

  {
    "vuki656/package-info.nvim",
    dependencies = { "MunifTanjim/nui.nvim" },
    ft = "json",
    opts = {},
    keys = {
      { "<leader>jv", run_package_info("toggle"), desc = "Toggle Dependency Versions" },
      { "<leader>ju", run_package_info("update"), desc = "Update Dependency" },
      { "<leader>jd", run_package_info("delete"), desc = "Delete Dependency" },
      { "<leader>ji", run_package_info("install"), desc = "Install New Dependency" },
      { "<leader>jc", run_package_info("change_version"), desc = "Change Dependency Version" },
    },
  },

  {
    "brianhuster/live-preview.nvim",
    cmd = "LivePreview",
    keys = {
      { "<leader>ol", "<cmd>LivePreview start<cr>", desc = "Live Preview Start" },
      { "<leader>oL", "<cmd>LivePreview close<cr>", desc = "Live Preview Stop" },
    },
  },
}
