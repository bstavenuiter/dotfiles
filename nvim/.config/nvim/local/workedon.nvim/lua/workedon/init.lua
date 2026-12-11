local M = {}

-- Square brackets in the text would break the surrounding markdown link
-- (e.g. an MR title like "[SHR-3277] feat: ..."), so strip them.
local function link(text, url)
    return string.format("[%s](%s)", (text:gsub("[%[%]]", "")), url)
end

-- Build the "(extra) — MR refs" suffix for a todo line.
local function suffix(extra, mrs)
    local out = ""
    if extra and extra ~= "" then
        out = out .. " (" .. extra .. ")"
    end
    if mrs and #mrs > 0 then
        out = out .. " — MR " .. table.concat(mrs, ", ")
    end
    return out
end

local function worked_on_items(cmd)
    if vim.fn.executable(cmd[1]) == 0 then
        return {}
    end
    local out = vim.fn.system(cmd)
    if vim.v.shell_error ~= 0 then
        return {}
    end
    local ok, data = pcall(vim.json.decode, out, { luanil = { object = true } })
    return ok and data.items or {}
end

-- What Argus and Rex saw that day (`argus worked-on`, `rex-cockpit-worked-on`): tickets landed as done and
-- Claude sessions that finished a turn, each with its ticket key (or nil).
local function argus_worked_on(offset)
    local argus = vim.fn.exepath("argus")
    if argus == "" then
        argus = vim.fn.expand("~/Applications/Argus.app/Contents/MacOS/Argus")
    end
    local sources = {
        worked_on_items({ argus, "worked-on", tostring(offset) }),
        worked_on_items({ vim.fn.expand("~/.local/bin/rex-cockpit-worked-on"), tostring(offset) }),
    }
    local items, seen = {}, {}
    for _, source in ipairs(sources) do
        for _, it in ipairs(source) do
            local id = it.key or ("title:" .. (it.title or ""))
            if not seen[id] then
                seen[id] = true
                table.insert(items, it)
            end
        end
    end
    return items
end

-- Combine Jira, GitLab and Argus activity for a day offset (0 = today, -1 =
-- yesterday) into WORK ON / REVIEWED todo lines, then insert them under the
-- date heading in the current buffer. Deduped by JIRA key; Jira takes
-- precedence, GitLab MR refs are appended to the matching Jira line.
local function WorkedOn(offset)
    offset = offset or 0

    local ok_j, jira = pcall(require, "jira")
    local ok_g, gitlab = pcall(require, "gitlab")

    local jira_items = ok_j and jira.worked_on(offset) or {}
    local gl_items = ok_g and gitlab.worked_on(offset) or {}
    local argus_items = argus_worked_on(offset)
    local target_date = ok_j and jira.offset_date(offset) or os.date("%Y-%m-%d")

    -- WORK ON, keyed by ticket so a Jira ticket and its MRs collapse to one line.
    local work, work_order = {}, {}
    local function work_add(key, entry)
        if not work[key] then
            work[key] = entry
            table.insert(work_order, key)
        end
        return work[key]
    end

    -- Jira first: it has precedence for the line's text and status.
    for _, it in ipairs(jira_items) do
        work_add(it.key, { text = link(it.summary, it.url), extra = it.transition, mrs = {} })
    end

    -- GitLab MRs I authored. Append their ref to an existing Jira line, or start
    -- a new line when Jira didn't surface the ticket.
    for _, it in ipairs(gl_items) do
        if it.category == "work" then
            local key = it.ticket or ("mr:" .. it.ref)
            local existing = work[key]
            if existing then
                table.insert(existing.mrs, it.ref)
            else
                work_add(key, { text = link(it.title, it.url), extra = it.actions, mrs = {} })
            end
        end
    end

    -- Argus: tickets and Claude sessions Jira and GitLab didn't surface, one line per ticket.
    for _, it in ipairs(argus_items) do
        local key = it.key or ("argus:" .. it.title)
        if not work[key] then
            local title = it.kind == "argus-ticket" and (it.key .. ": " .. it.title) or it.title
            local text = it.url and link(title, it.url) or (title:gsub("[%[%]]", ""))
            work_add(key, { text = text, extra = it.kind == "argus-ticket" and it.detail or nil, mrs = {} })
        end
    end

    -- REVIEWED: MRs authored by others, excluding anything already under WORK ON.
    local review, review_order = {}, {}
    for _, it in ipairs(gl_items) do
        if it.category == "review" then
            local key = it.ticket or ("mr:" .. it.ref)
            if not work[key] and not review[key] then
                review[key] = { text = link(it.title, it.url), extra = it.actions }
                table.insert(review_order, key)
            end
        end
    end

    local lines = {}
    for _, key in ipairs(work_order) do
        local e = work[key]
        table.insert(lines, "- [X] WORK ON: " .. e.text .. suffix(e.extra, e.mrs))
    end
    for _, key in ipairs(review_order) do
        local e = review[key]
        table.insert(lines, "- [X] REVIEWED: " .. e.text .. suffix(e.extra))
    end

    if #lines == 0 then
        vim.notify("Nothing worked on or reviewed " .. target_date, vim.log.levels.INFO)
        return
    end

    if not (ok_j and jira.insert_worklines) then
        vim.notify("jira.nvim (insert_worklines) is required by workedon", vim.log.levels.ERROR)
        return
    end
    jira.insert_worklines(lines, target_date)
    vim.notify(string.format("Added %d item(s) for %s", #lines, target_date), vim.log.levels.INFO)
end

M.setup = function()
    vim.api.nvim_create_user_command("WorkedOn", function(opts)
        WorkedOn(tonumber(opts.fargs[1]) or 0)
    end, {
        nargs = "?",
        desc = "Insert worked-on + reviewed items (Jira + GitLab) under the date heading (arg: day offset, e.g. -1)",
    })
end

return M
