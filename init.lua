-- rift-increment: `<C-a>` and `<C-x>` like Vim. They add 1 to, or take 1
-- from, the number under the cursor, or the next number on the line if the
-- cursor isn't on one.
--
-- A `-` right before a number counts as its sign. Hex (`0x1f`) and binary
-- (`0b101`) work too, and keep their width and the case of their letters.
-- Leading zeros keep a number's width, so 007 becomes 008. Afterwards the
-- cursor sits on the number's last character.
--
-- rift doesn't pass counts to plugins, so `5<C-a>` only adds 1. Use
-- `:Increment 5` or `:Decrement 5` instead.
local M = {
  name = "rift-increment",
  version = "0.2.0",
  api_level = 1,
  options = {
    increment = { type = "string", default = "<C-a>", desc = "Key that adds 1 (\"\" for none)" },
    decrement = { type = "string", default = "<C-x>", desc = "Key that subtracts 1 (\"\" for none)" },
  },
}

-- Every number on the line, in order, as { s, e, kind }. `s` and `e` are
-- byte positions, and `s` includes any sign or 0x / 0b.
local function numbers(line)
  local found, i = {}, 1
  while i <= #line do
    local s, e = line:find("0[xX]%x+", i)
    local kind = "hex"
    local bs, be = line:find("0[bB][01]+", i)
    local ds, de = line:find("%d+", i)
    if not ds then break end
    -- `0x1f` is one hex number, not a 0 followed by something else.
    if s == ds then
      kind = "hex"
    elseif bs == ds then
      s, e, kind = bs, be, "bin"
    else
      s, e, kind = ds, de, "dec"
      if s > 1 and line:sub(s - 1, s - 1) == "-" then s = s - 1 end
    end
    found[#found + 1] = { s = s, e = e, kind = kind }
    i = e + 1
  end
  return found
end

local function format_number(text, kind, delta)
  if kind == "hex" then
    local prefix, digits = text:sub(1, 2), text:sub(3)
    -- Like Vim, hex never goes negative: 0x0 minus 1 wraps around to
    -- 0xffffffffffffffff. Lua's %x already prints negatives that way.
    local n = math.tointeger(tonumber(digits, 16)) + delta
    local fmt = digits:match("%u") and "%0" .. #digits .. "X" or "%0" .. #digits .. "x"
    return prefix .. string.format(fmt, n)
  elseif kind == "bin" then
    local prefix, digits = text:sub(1, 2), text:sub(3)
    local n = tonumber(digits, 2) + delta
    if n < 0 then n = 0 end
    local bits = {}
    repeat
      table.insert(bits, 1, tostring(n & 1))
      n = n >> 1
    until n == 0
    local out = table.concat(bits)
    if #out < #digits then out = string.rep("0", #digits - #out) .. out end
    return prefix .. out
  else
    local neg = text:sub(1, 1) == "-"
    local digits = neg and text:sub(2) or text
    local n = tonumber(digits) * (neg and -1 or 1) + delta
    local out = tostring(math.abs(n))
    -- Pad back out to the old width if it had leading zeros.
    if digits:match("^0%d") and #out < #digits then
      out = string.rep("0", #digits - #out) .. out
    end
    return (n < 0 and "-" or "") .. out
  end
end

function M.add(delta)
  local buf = rift.buf()
  if buf:info().kind ~= "file" then return end
  local win = rift.win()
  local cur = win:cursor()
  local row = cur.row
  local line = buf:line(row)
  -- Columns are 0-based bytes; `cur.col + 1` is the 1-based byte index.
  for _, num in ipairs(numbers(line)) do
    if num.e >= cur.col + 1 then
      local text = line:sub(num.s, num.e)
      local new = format_number(text, num.kind, delta)
      local new_line = line:sub(1, num.s - 1) .. new .. line:sub(num.e + 1)
      buf:set_lines(row, row, { new_line })
      win:set_cursor({ row = row, col = num.s + #new - 2 })
      return
    end
  end
end

function M.setup(opts)
  rift.cmd.register("Increment", function(ctx)
    M.add(tonumber(ctx.args[1]) or 1)
  end, { desc = "Add N (default 1) to the number at or after the cursor" })
  rift.cmd.register("Decrement", function(ctx)
    M.add(-(tonumber(ctx.args[1]) or 1))
  end, { desc = "Subtract N (default 1) from the number at or after the cursor" })
  if opts.increment ~= "" then
    rift.map.set("n", opts.increment, function() M.add(1) end, { desc = "Increment the number" })
  end
  if opts.decrement ~= "" then
    rift.map.set("n", opts.decrement, function() M.add(-1) end, { desc = "Decrement the number" })
  end
end

return M
