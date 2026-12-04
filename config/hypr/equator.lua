-- Equator tiling layout: 1 window fills the area, 2 windows sit side by
-- side, and 3 or more windows fill 2 rows that meet at the middle line.
-- The top row holds ceil(n/2) windows and the bottom row floor(n/2).
-- Boxes tile the area edge to edge. Hyprland removes gaps_out from the
-- area and adds gaps_in when it places each box.
local M = {}

local function row(boxes, count, x, y, w, h)
  for i = 0, count - 1 do
    local left = x + math.floor(w * i / count)
    local right = x + math.floor(w * (i + 1) / count)
    boxes[#boxes + 1] = { x = left, y = y, w = right - left, h = h }
  end
end

function M.boxes(n, area)
  local boxes = {}
  if n <= 2 then
    row(boxes, n, area.x, area.y, area.w, area.h)
    return boxes
  end
  local top_h = math.floor(area.h / 2)
  row(boxes, math.ceil(n / 2), area.x, area.y, area.w, top_h)
  row(boxes, math.floor(n / 2), area.x, area.y + top_h, area.w, area.h - top_h)
  return boxes
end

return M
