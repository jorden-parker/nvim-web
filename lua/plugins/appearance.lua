return {
  { "LazyVim/LazyVim", opts = { colorscheme = "catppuccin" } },
  {
    "catppuccin",
    opts = {
      flavour = "mocha",
      dim_inactive = { enabled = true, shade = "dark", percentage = 0.15 },
      styles = { comments = { "italic" }, conditionals = { "italic" }, keywords = { "italic" } },
    },
  },
  {
    "folke/snacks.nvim",
    opts = {
      picker = {
        win = { input = { keys = { ["<Esc>"] = { "cancel", mode = { "n", "i" } } } } },
        sources = {
          explorer = {
            hidden = true,
            ignored = true,
            exclude = { ".git", ".DS_Store" },
            layout = { layout = { width = 34 } },
            win = { input = { keys = { ["<Esc>"] = "cancel" } } },
          },
        },
      },
    },
  },
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      if not opts.options then
        return
      end
      opts.options.section_separators = { left = "", right = "" }
      opts.options.component_separators = { left = "", right = "" }
    end,
  },
}
