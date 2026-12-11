return {
    "fdarian/rex-navigator",
    opts = { mappings = false },
    config = function(_, opts)
        local navigator = require("rex-navigator")
        navigator.setup(opts)

        local multicursor = vim.api.nvim_create_namespace("nvim.multicursor")
        local window_letters = navigator.navigable_letters

        navigator.navigable_letters = function()
            local letters = window_letters()
            local has_multicursors = #vim.api.nvim_buf_get_extmarks(0, multicursor, 0, -1, { limit = 1 }) > 0
            if has_multicursors and not letters:find("l", 1, true) then
                letters = letters .. "l"
            end
            return letters
        end

        vim.api.nvim_create_autocmd("SafeState", {
            group = vim.api.nvim_create_augroup("RexNavigatorMulticursor", { clear = true }),
            callback = function()
                if vim.env.TMUX or vim.api.nvim_win_get_config(0).relative ~= "" then
                    return
                end
                local titlestring = "nvim[" .. navigator.navigable_letters() .. "] %t"
                if vim.o.titlestring ~= titlestring then
                    vim.o.titlestring = titlestring
                end
            end,
        })
    end,
}
