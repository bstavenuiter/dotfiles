local notes = require("sidebar.notes")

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
  { title = "Agent notes", color = "\27[33m", rows = function(context) return note_rows(context, false) end },
  { title = "Runbooks", color = "\27[36m", rows = function(context) return note_rows(context, true) end },
}
