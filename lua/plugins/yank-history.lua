return {
  "gbprod/yanky.nvim",
  keys = {
    { "<leader>p", false, mode = { "n", "x" } },
    {
      "<leader>sy",
      function()
        Snacks.picker.yanky()
      end,
      mode = { "n", "x" },
      desc = "Yank History",
    },
  },
}
