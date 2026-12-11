local notes = require("sidebar.notes")
local for_you = require("sidebar.for_you")
local links = require("sidebar.links")

local function note_rows(context, runbooks)
  local rows = {}
  for _, file in ipairs(context.files) do
    if notes.is_runbook(file) == runbooks then
      rows[#rows + 1] = { title = file.name, mtime = file.mtime, path = file.path }
    end
  end
  return rows
end

return {
  {
    title = "For you", color = "\27[35m",
    rows = function(context) return for_you.rows(context.key) end,
    errors = function(context) return for_you.errors(context.key) end,
  },
  {
    title = "Links", color = "\27[34m",
    rows = function(context) return links.rows(context.folder, context.key, for_you.rows(context.key)) end,
  },
  { title = "Agent notes", color = "\27[33m", rows = function(context) return note_rows(context, false) end },
  { title = "Runbooks", color = "\27[36m", rows = function(context) return note_rows(context, true) end },
}
