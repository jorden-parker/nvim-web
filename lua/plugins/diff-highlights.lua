return {
  {
    "lewis6991/gitsigns.nvim",
    opts = {
      word_diff = true,
    },
  },

  {
    "lewis6991/gitsigns.nvim",
    opts = function()
      local diff_highlights = require("diff_highlights")
      diff_highlights.setup()
      Snacks.toggle({
        name = "Diff Highlights",
        get = diff_highlights.is_shown,
        set = diff_highlights.show,
      }):map("<leader>uH")
      Snacks.toggle({
        name = "Diff Against Base Branch",
        get = diff_highlights.is_compared_with_base_branch,
        set = diff_highlights.compare_with_base_branch,
      }):map("<leader>uB")
    end,
  },
}
