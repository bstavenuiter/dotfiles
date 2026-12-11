local dir = PANDOC_STATE.input_files[1]:match("^(.*)/") or "."

local function absolute(target)
  if target == "" or target:match("^#") or target:match("^%a[%w+.-]*:") then return target end
  if target:sub(1, 1) ~= "/" then target = dir .. "/" .. target end
  return "file://" .. target
end

function Link(link)
  link.target = absolute(link.target)
  return link
end

function Image(image)
  image.src = absolute(image.src)
  return image
end
