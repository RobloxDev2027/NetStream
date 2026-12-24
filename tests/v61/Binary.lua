--!strict
--!native
--!optimize 2
-- Modern-only fixed schema codec. No legacy descriptors or fallback.
local Binary = {}
local MAGIC = 0xA5
local HEADER = 8
local MAX_SAFE = 9007199254740991
local MAX_F32 = 3.4028234663852886e38
local MAX_BYTES = 8192
local MAX_COUNT = 255
local function integer(n: any): boolean
	return type(n) == "number" and n % 1 == 0 and math.abs(n) <= MAX_SAFE
end
local function finite(n: any): boolean
	return type(n) == "number" and math.isfinite(n)
end
local function field(kind: string, width: number, lo: number?, hi: number?, optional: boolean?): any
	return table.freeze({kind = kind, width = width, lo = lo, hi = hi, optional = optional == true})
end
local Types = {} :: any
function Types.UInt(width: number): any
	assert(integer(width) and width >= 1 and width <= 32, "UInt width must be 1..32")
	return field("uint", width, 0, 2 ^ width - 1)
end
function Types.Int(width: number): any
	assert(integer(width) and width >= 1 and width <= 32, "Int width must be 1..32")
	return field("int", width, -2 ^ (width - 1), 2 ^ (width - 1) - 1)
end
function Types.Range(lo: number, hi: number): any
	assert(integer(lo) and integer(hi) and hi >= lo and hi - lo <= 4294967295, "Range must fit in 32 bits")
	local width = 1
	while 2 ^ width - 1 < hi - lo do width += 1 end
	return field("range", width, lo, hi)
end
-- Round each component onto a signed power-of-two grid. All grid points fit in F32.
function Types.QuantizedVector3(bits: number, fractionalBits: number): any
	assert(integer(bits) and bits >= 2 and bits <= 24, "Vector width must be 2..24")
	assert(integer(fractionalBits) and fractionalBits >= 0 and fractionalBits <= 24, "Invalid fractional precision")
	return field("qvector", 3*bits, bits, fractionalBits)
end
Types.Vector3 = field("vector", 96)
Types.Bool = field("bool", 1)
Types.F32 = field("f32", 32)
Types.F64 = field("f64", 64)
Types.String = field("string", 16)
Types.Buffer = field("buffer", 16)
for _, width in {8, 16, 32} do
	Types["U" .. width] = Types.UInt(width)
	Types["I" .. width] = Types.Int(width)
end
function Types.Optional(base: any): any
	assert(type(base) == "table" and getmetatable(base) == nil and base.optional == false, "Optional expects a nonoptional field")
	return field(base.kind, base.width, base.lo, base.hi, true)
end
Binary.Types = table.freeze(Types)
Binary.HeaderBytes = HEADER
Binary.MaxBytes = MAX_BYTES
Binary.MaxCount = MAX_COUNT
local function canonical(f: any): any
	assert(type(f) == "table" and getmetatable(f) == nil and type(f.optional) == "boolean", "Invalid schema field")
	local base: any
	if f.kind == "uint" then base = Types.UInt(f.width)
	elseif f.kind == "int" then base = Types.Int(f.width)
	elseif f.kind == "range" then base = Types.Range(f.lo, f.hi)
	elseif f.kind == "qvector" then base = Types.QuantizedVector3(f.lo, f.hi)
	elseif f.kind == "vector" then base = Types.Vector3
	elseif f.kind == "bool" then base = Types.Bool
	elseif f.kind == "f32" then base = Types.F32
	elseif f.kind == "f64" then base = Types.F64
	elseif f.kind == "string" then base = Types.String
	elseif f.kind == "buffer" then base = Types.Buffer
	else error("Unknown schema field", 2) end
	assert(f.width == base.width and f.lo == base.lo and f.hi == base.hi, "Invalid schema field bounds")
	return if f.optional then Types.Optional(base) else base
end
local function numericPlan(fields: {any}, stride: number?): any
	if not stride or stride == 0 then return nil end
	local ops = table.create(#fields)
	local offset = 0
	for i, f in fields do
		if f.kind == "vector" or f.kind == "qvector" then return nil end
		local float = f.kind == "f32" or f.kind == "f64"
		if float and (stride % 8 ~= 0 or offset % 8 ~= 0) then return nil end
		local width = f.width
		local modulus = 2 ^ width
		local op: any = {offset = offset, width = width}
		if float then
			op.write = if width == 32 then buffer.writef32 else buffer.writef64
			op.read = if width == 32 then buffer.readf32 else buffer.readf64
		elseif f.kind == "bool" then op.boolean = true
		elseif f.kind == "int" then op.sign = modulus / 2; op.modulus = modulus
		elseif f.kind == "range" then op.bias = f.lo; op.max = f.hi - f.lo end
		ops[i] = table.freeze(op)
		offset += width
	end
	return table.freeze(ops)
end
-- Only one immutable field per key. Multi-field schemas can contain mutable tables.
local descriptorCache: {[any]: any} = setmetatable({}, {__mode="k"})
local descriptorSlots: {any} = setmetatable({}, {__mode="v"}) :: any
local descriptorCursor = 0
function Binary.ClearCache()
	table.clear(descriptorCache)
	table.clear(descriptorSlots)
	descriptorCursor = 0
end
function Binary.Compile(spec: any): any
	assert(type(spec) == "table", "Schema required")
	assert(getmetatable(spec) == nil, "Schema must be a plain table")
	local key = nil :: any
	if rawget(spec, "kind") ~= nil then
		if table.isfrozen(spec) then
			key = spec
			if descriptorCache[key] then return descriptorCache[key] end
		end
		spec = {spec}
	end
	local count = #spec
	assert(count <= 64, "Schema limit: 64 fields")
	for index in next, spec do assert(integer(index) and index >= 1 and index <= count, "Schema must be dense") end
	local fields: {any} = table.create(count)
	local parts = table.create(count)
	local minBits = 0
	local fixedBits = 0 :: number?
	local needsScratch = false
	for i = 1, count do
		local f = canonical(rawget(spec, i))
		fields[i] = f
		parts[i] = string.format("%s:%d:%s:%s:%d", f.kind, f.width, if f.lo == nil then "" else string.format("%.0f", f.lo), if f.hi == nil then "" else string.format("%.0f", f.hi), if f.optional then 1 else 0)
		minBits += if f.optional then 1 else f.width
		if f.optional or f.kind == "string" or f.kind == "buffer" then fixedBits = nil
		elseif fixedBits ~= nil then fixedBits += f.width end
		if f.kind == "f32" or f.kind == "f64" or f.kind == "vector" then needsScratch = true end
	end
	local signature = table.concat(parts, "|")
	local hash = 5381
	for i = 1, #signature do hash = bit32.bxor((hash * 33) % 4294967296, string.byte(signature, i)) end
	local scalar: any = if count == 1 and fields[1].kind == "uint" and not fields[1].optional then fields[1] else nil
	local group = if scalar and scalar.width <= 16 then math.floor(32 / scalar.width) else 1
	local vectorOnly = count == 1 and fields[1].kind == "vector" and not fields[1].optional
	-- false selects the aligned Vector3 path. nil selects the generic codec.
	local plan = if vectorOnly then false elseif scalar then nil else numericPlan(fields, fixedBits)
	local schema = table.freeze({plan = plan, fields = table.freeze(fields), count = count, signature = signature, hash = hash, minBits = minBits, fixedBits = fixedBits, needsScratch = needsScratch, scalar = scalar, group = group})
	if key then
		descriptorCursor = descriptorCursor % 64 + 1
		local previous = descriptorSlots[descriptorCursor]
		if previous then descriptorCache[previous] = nil end
		descriptorSlots[descriptorCursor] = key
		descriptorCache[key] = schema
	end
	return schema
end
local function prepare(schema: any, maxBytes: number, ...: any): any
	assert(select("#", ...) == schema.count, "Argument count does not match schema")
	local row = table.pack(...) :: any
	local bits = 0
	local hasBuffer = false
	local maxBits = (maxBytes - HEADER) * 8
	assert(schema.minBits <= maxBits, "Message too large")
	for i = 1, schema.count do
		local f = schema.fields[i]
		local value = row[i]
		if f.optional then
			bits += 1
			if value == nil then continue end
		end
		if f.kind == "uint" or f.kind == "int" or f.kind == "range" then
			assert(integer(value) and value >= f.lo and value <= f.hi, "Integer out of range")
		elseif f.kind == "qvector" then
			local span, step = 2^(f.lo-1-f.hi), 2^(-f.hi)
			local hi = span-step
			assert(type(value) == "vector" and value.X >= -span and value.X <= hi and value.Y >= -span and value.Y <= hi
				and value.Z >= -span and value.Z <= hi, "Vector outside quantization range")
		elseif f.kind == "vector" then assert(type(value) == "vector" and finite(value.X) and finite(value.Y) and finite(value.Z), "Invalid Vector3")
		elseif f.kind == "bool" then assert(type(value) == "boolean", "Expected boolean")
		elseif f.kind == "f32" then assert(finite(value) and math.abs(value) <= MAX_F32, "Invalid F32")
		elseif f.kind == "f64" then assert(finite(value), "Invalid F64")
		elseif f.kind == "string" or f.kind == "buffer" then
			assert(typeof(value) == f.kind, "Invalid binary/string value")
			local len = if f.kind == "string" then #value else buffer.len(value)
			assert(len <= MAX_BYTES - HEADER, "Value too large")
			bits += len * 8
			if f.kind == "buffer" then hasBuffer = true end
		else error("Unknown field", 2) end
		bits += f.width
		assert(bits <= maxBits, "Message too large")
	end
	assert(bits <= maxBits, "Message too large")
	-- Validate the entire tuple and size before copying any mutable payload.
	if hasBuffer then
		for i = 1, schema.count do
			local value = row[i]
			if schema.fields[i].kind == "buffer" and value ~= nil then
				local len = buffer.len(value)
				local snapshot = buffer.create(len)
				if len > 0 then buffer.copy(snapshot, 0, value) end
				row[i] = snapshot
			end
		end
	end
	row.bits = bits
	return row
end
function Binary.Prepare(schema: any, ...: any): any
	return prepare(schema, MAX_BYTES, ...)
end
function Binary.PrepareLimited(schema: any, maxBytes: number, ...: any): any
	assert(integer(maxBytes) and maxBytes >= HEADER and maxBytes <= MAX_BYTES, "Invalid packet limit")
	return prepare(schema, maxBytes, ...)
end
local function writeBits(data: buffer, pos: number, width: number, value: number): number
	if pos % 8 == 0 then
		if width == 8 then buffer.writeu8(data, pos / 8, value)
		elseif width == 16 then buffer.writeu16(data, pos / 8, value)
		elseif width == 32 then buffer.writeu32(data, pos / 8, value)
		else buffer.writebits(data, pos, width, value) end
	else buffer.writebits(data, pos, width, value) end
	return pos + width
end
local function readBits(data: buffer, pos: number, width: number, limit: number): (number, number)
	assert(pos + width <= limit, "Truncated packet")
	local value: number
	if pos % 8 == 0 then
		if width == 8 then value = buffer.readu8(data, pos / 8)
		elseif width == 16 then value = buffer.readu16(data, pos / 8)
		elseif width == 32 then value = buffer.readu32(data, pos / 8)
		else value = buffer.readbits(data, pos, width) end
	else value = buffer.readbits(data, pos, width) end
	return value, pos + width
end
local function writeBytes(data: buffer, pos: number, value: buffer, len: number): number
	if pos % 8 == 0 then
		if len > 0 then buffer.copy(data, pos / 8, value, 0, len) end
		return pos + len * 8
	end
	local i = 0
	while i + 4 <= len do pos = writeBits(data, pos, 32, buffer.readu32(value, i)); i += 4 end
	while i < len do pos = writeBits(data, pos, 8, buffer.readu8(value, i)); i += 1 end
	return pos
end
local function readBytes(data: buffer, pos: number, len: number, limit: number): (buffer, number)
	assert(len <= MAX_BYTES - HEADER and pos + len * 8 <= limit, "Truncated byte field")
	local output = buffer.create(len)
	if pos % 8 == 0 then
		if len > 0 then buffer.copy(output, 0, data, pos / 8, len) end
		return output, pos + len * 8
	end
	local i = 0
	while i + 4 <= len do buffer.writeu32(output, i, buffer.readbits(data, pos, 32)); pos += 32; i += 4 end
	while i < len do buffer.writeu8(output, i, buffer.readbits(data, pos, 8)); pos += 8; i += 1 end
	return output, pos
end
local function writeField(data: buffer, pos: number, f: any, value: any, scratch: buffer?): number
	if f.optional then
		pos = writeBits(data, pos, 1, if value == nil then 0 else 1)
		if value == nil then return pos end
	end
	if f.kind == "qvector" then
		local w, scale, bias = f.lo, 2^f.hi, 2^(f.lo-1)
		buffer.writebits(data,pos,w,math.round(value.X*scale)+bias)
		buffer.writebits(data,pos+w,w,math.round(value.Y*scale)+bias)
		buffer.writebits(data,pos+2*w,w,math.round(value.Z*scale)+bias)
		return pos + f.width
	end
	if f.kind == "vector" then
		if pos % 8 == 0 then
			local offset = pos / 8
			buffer.writef32(data, offset, value.X)
			buffer.writef32(data, offset+4, value.Y)
			buffer.writef32(data, offset+8, value.Z)
		else
			local temp = assert(scratch)
			buffer.writef32(temp, 0, value.X)
			buffer.writebits(data, pos, 32, buffer.readu32(temp, 0))
			buffer.writef32(temp, 0, value.Y)
			buffer.writebits(data, pos+32, 32, buffer.readu32(temp, 0))
			buffer.writef32(temp, 0, value.Z)
			buffer.writebits(data, pos+64, 32, buffer.readu32(temp, 0))
		end
		return pos + 96
	end
	if f.kind == "uint" then return writeBits(data, pos, f.width, value) end
	if f.kind == "int" then return writeBits(data, pos, f.width, if value < 0 then value + 2 ^ f.width else value) end
	if f.kind == "range" then return writeBits(data, pos, f.width, value - f.lo) end
	if f.kind == "bool" then return writeBits(data, pos, 1, if value then 1 else 0) end
	if f.kind == "f32" or f.kind == "f64" then
		if pos % 8 == 0 then
			if f.width == 32 then buffer.writef32(data, pos / 8, value) else buffer.writef64(data, pos / 8, value) end
			return pos + f.width
		end
		local temp = assert(scratch, "Missing float scratch")
		if f.width == 32 then buffer.writef32(temp, 0, value) else buffer.writef64(temp, 0, value) end
		return writeBytes(data, pos, temp, f.width / 8)
	end
	local len = if f.kind == "string" then #value else buffer.len(value)
	pos = writeBits(data, pos, 16, len)
	if f.kind == "string" and pos % 8 == 0 then
		if len > 0 then buffer.writestring(data, pos / 8, value) end
		return pos + len * 8
	end
	return writeBytes(data, pos, if f.kind == "string" then buffer.fromstring(value) else value, len)
end
local function readField(data: buffer, pos: number, limit: number, f: any, scratch: buffer?): (any, number)
	if f.optional then
		local present: number
		present, pos = readBits(data, pos, 1, limit)
		if present == 0 then return nil, pos end
	end
	if f.kind == "qvector" then
		assert(pos+f.width <= limit, "Truncated quantized vector")
		local w, step, bias = f.lo, 2^(-f.hi), 2^(f.lo-1)
		local x = (buffer.readbits(data,pos,w)-bias)*step
		local y = (buffer.readbits(data,pos+w,w)-bias)*step
		local z = (buffer.readbits(data,pos+2*w,w)-bias)*step
		return vector.create(x,y,z), pos+f.width
	end
	if f.kind == "vector" then
		assert(pos+96 <= limit, "Truncated Vector3")
		local x,y,z
		if pos % 8 == 0 then
			local offset = pos / 8
			x,y,z = buffer.readf32(data,offset),buffer.readf32(data,offset+4),buffer.readf32(data,offset+8)
		else
			local temp = assert(scratch)
			buffer.writeu32(temp,0,buffer.readbits(data,pos,32))
			x = buffer.readf32(temp,0)
			buffer.writeu32(temp,0,buffer.readbits(data,pos+32,32))
			y = buffer.readf32(temp,0)
			buffer.writeu32(temp,0,buffer.readbits(data,pos+64,32))
			z = buffer.readf32(temp,0)
		end
		assert(finite(x) and finite(y) and finite(z), "Nonfinite Vector3")
		return vector.create(x,y,z), pos+96
	end
	if f.kind == "uint" or f.kind == "int" or f.kind == "range" or f.kind == "bool" then
		local value: number
		value, pos = readBits(data, pos, f.width, limit)
		if f.kind == "bool" then return value ~= 0, pos end
		if f.kind == "int" and value >= 2 ^ (f.width - 1) then value -= 2 ^ f.width end
		if f.kind == "range" then assert(value <= f.hi - f.lo, "Invalid range encoding"); value += f.lo end
		return value, pos
	end
	if f.kind == "f32" or f.kind == "f64" then
		assert(pos + f.width <= limit, "Truncated float")
		local value: number
		if pos % 8 == 0 then
			value = if f.width == 32 then buffer.readf32(data, pos / 8) else buffer.readf64(data, pos / 8)
		else
			local temp = assert(scratch, "Missing float scratch")
			buffer.writeu32(temp, 0, buffer.readbits(data, pos, 32))
			if f.width == 64 then buffer.writeu32(temp, 4, buffer.readbits(data, pos + 32, 32)) end
			value = if f.width == 32 then buffer.readf32(temp, 0) else buffer.readf64(temp, 0)
		end
		assert(finite(value), "Nonfinite float")
		return value, pos + f.width
	end
	local len: number
	len, pos = readBits(data, pos, 16, limit)
	assert(len <= MAX_BYTES - HEADER and pos + len * 8 <= limit, "Truncated byte field")
	if f.kind == "string" and pos % 8 == 0 then return if len == 0 then "" else buffer.readstring(data, pos / 8, len), pos + len * 8 end
	local value: buffer
	value, pos = readBytes(data, pos, len, limit)
	return if f.kind == "string" then buffer.tostring(value) else value, pos
end
local function allocatePacket(schema: any, id: number, count: number, bytes: number): buffer
	assert(bytes <= MAX_BYTES, "Packet too large")
	local data = buffer.create(bytes)
	buffer.writeu8(data, 0, MAGIC)
	buffer.writeu16(data, 1, id)
	buffer.writeu32(data, 3, schema.hash)
	buffer.writeu8(data, 7, count)
	return data
end
-- Encode an entire caller-owned array without allocating a queue snapshot.
function Binary.EncodeCheckedValues(schema: any, id: number, values: {any}, count: number): buffer
	local f = schema.fields[1]
	assert(schema.count == 1 and not f.optional and (f.kind == "uint" or f.kind == "bool" or f.kind == "vector"), "Invalid batch schema")
	assert(integer(id) and id > 0 and id <= 65535 and integer(count) and count > 0 and count <= MAX_COUNT, "Invalid batch header")
	assert(type(values) == "table" and getmetatable(values) == nil and #values == count, "Expected a plain array")
	local width = f.width
	local data = allocatePacket(schema, id, count, HEADER + math.ceil(count * width / 8))
	local n = 0
	if f.kind == "uint" and width == 16 then
		for k, v in values do
			n += 1
			if k ~= n or type(v) ~= "number" or v < 0 or v > 65535 or v%1 ~= 0 then error("Invalid UInt array") end
			buffer.writeu16(data, HEADER+(n-1)*2, v)
		end
	elseif f.kind == "uint" then
		local hi, pos = f.hi, HEADER * 8
		for k, v in values do
			n += 1
			if k ~= n or type(v) ~= "number" or v < 0 or v > hi or v%1 ~= 0 then error("Invalid UInt array") end
			buffer.writebits(data, pos, width, v)
			pos += width
		end
	elseif f.kind == "bool" then
		for k, v in values do
			n += 1
			if k ~= n or type(v) ~= "boolean" then error("Invalid Bool array") end
			if v then buffer.writebits(data, HEADER*8+n-1, 1, 1) end
		end
	else
		local pos = HEADER
		for k, v in values do
			n += 1
			if k ~= n or type(v) ~= "vector" or not math.isfinite(v.X) or not math.isfinite(v.Y) or not math.isfinite(v.Z) then error("Invalid Vector3 array") end
			buffer.writef32(data, pos, v.X)
			buffer.writef32(data, pos+4, v.Y)
			buffer.writef32(data, pos+8, v.Z)
			pos += 12
		end
	end
	assert(n == count, "Expected dense array")
	return data
end
-- Input values are already checked and privately owned by the transport.
function Binary.EncodeValues(schema: any, id: number, values: {any}, first: number, count: number): buffer
	local f = schema.fields[1]
	assert(schema.count == 1 and not f.optional and (f.kind == "uint" or f.kind == "bool" or f.kind == "vector"), "Invalid batch schema")
	assert(integer(id) and id > 0 and id <= 65535 and integer(count) and count > 0 and count <= MAX_COUNT, "Invalid batch header")
	assert(integer(first) and first > 0 and first+count-1 <= #values, "Invalid batch bounds")
	local width = f.width
	local data = allocatePacket(schema, id, count, HEADER + math.ceil(count * width / 8))
	local pos = HEADER * 8
	local last = first + count - 1
	if f.kind == "bool" then
		for i = first, last do
			if values[i] then buffer.writebits(data, pos, 1, 1) end
			pos += 1
		end
	elseif f.kind == "vector" then
		local offset = HEADER
		for i = first, last do
			local v = values[i]
			buffer.writef32(data, offset, v.X)
			buffer.writef32(data, offset+4, v.Y)
			buffer.writef32(data, offset+8, v.Z)
			offset += 12
		end
	elseif width == 16 then
		for i = first, last do buffer.writeu16(data, HEADER+(i-first)*2, values[i]) end
	elseif width == 8 then
		for i = first, last do buffer.writeu8(data, HEADER+i-first, values[i]) end
	else
		for i = first, last do buffer.writebits(data, pos, width, values[i]); pos += width end
	end
	return data
end
function Binary.EncodeScalar(schema: any, id: number, ...: any): buffer
	assert(schema.scalar ~= nil and select("#", ...) == 1, "Expected one unsigned scalar")
	assert(integer(id) and id >= 1 and id <= 65535, "Invalid route ID")
	local value = ...
	local f = schema.scalar
	assert(integer(value) and value >= 0 and value <= f.hi, "Integer out of range")
	local width = f.width
	local data = buffer.create(HEADER + math.ceil(width / 8))
	buffer.writeu8(data, 0, MAGIC)
	buffer.writeu16(data, 1, id)
	buffer.writeu32(data, 3, schema.hash)
	buffer.writeu8(data, 7, 1)
	if width == 16 then buffer.writeu16(data, HEADER, value)
	else buffer.writebits(data, HEADER * 8, width, value) end
	return data
end
function Binary.Encode(schema: any, id: number, rows: {any}, first: number, count: number, grouped: boolean?): buffer
	assert(integer(id) and id >= 1 and id <= 65535 and integer(count) and count >= 1 and count <= MAX_COUNT, "Invalid packet header")
	assert(integer(first) and first >= 1 and first + count - 1 <= #rows, "Invalid row interval")
	local bits = 0
	if schema.fixedBits ~= nil then bits = schema.fixedBits * count
	else for i = first, first + count - 1 do bits += rows[i].bits end end
	local bytes = HEADER + math.ceil(bits / 8)
	local data = allocatePacket(schema, id, count, bytes)
	local pos = HEADER * 8
	if schema.scalar then
		local width = schema.scalar.width
		local group = if grouped == false then 1 else schema.group
		local i = first
		local last = first + count - 1
		local base = 2 ^ width
		while group > 1 and i + group - 1 <= last do
			local word = 0
			if width == 8 then
				word = rows[i][1] + rows[i + 1][1] * 256 + rows[i + 2][1] * 65536 + rows[i + 3][1] * 16777216
			elseif width == 16 then
				word = rows[i][1] + rows[i + 1][1] * 65536
			else
				local factor = 1
				for j = 0, group - 1 do word += rows[i + j][1] * factor; factor *= base end
			end
			pos = writeBits(data, pos, width * group, word)
			i += group
		end
		while i <= last do pos = writeBits(data, pos, width, rows[i][1]); i += 1 end
	elseif schema.plan then
		for i = first, first + count - 1 do
			local row = rows[i]
			for j, op in schema.plan do
				local value = row[j]
				local at = pos + op.offset
				if op.write then
					op.write(data, at / 8, value)
				else
					if op.boolean then value = if value then 1 else 0
					elseif op.bias then value -= op.bias
					elseif op.sign and value < 0 then value += op.modulus end
					buffer.writebits(data, at, op.width, value)
				end
			end
			pos += schema.fixedBits
		end
	else
		local scratch = if schema.needsScratch and schema.plan ~= false then buffer.create(8) else nil
		for i = first, first + count - 1 do
			local row = rows[i]
			for j = 1, schema.count do pos = writeField(data, pos, schema.fields[j], row[j], scratch) end
		end
	end
	assert(pos == HEADER * 8 + bits, "Encoder size mismatch")
	return data
end
-- Non-throwing header inspection for the receive hot path.
function Binary.TryHeader(data: any): (number?, number?, number?)
	if typeof(data) ~= "buffer" then return nil, nil, nil end
	local size = buffer.len(data)
	if size < HEADER or size > MAX_BYTES or buffer.readu8(data, 0) ~= MAGIC then return nil, nil, nil end
	local id = buffer.readu16(data, 1)
	local count = buffer.readu8(data, 7)
	if id == 0 or count == 0 then return nil, nil, nil end
	return id, buffer.readu32(data, 3), count
end
function Binary.Header(data: any): (number, number, number)
	local id, hash, count = Binary.TryHeader(data)
	assert(id ~= nil and hash ~= nil and count ~= nil, "Invalid or unsupported packet header")
	return id, hash, count
end
function Binary.Decode(schema: any, id: number, data: buffer, grouped: boolean?): {any}
	local routeId, hash, count = Binary.Header(data)
	assert(routeId == id and hash == schema.hash, "Schema or route mismatch")
	local pos = HEADER * 8
	local limit = buffer.len(data) * 8
	if schema.scalar and count == 1 then
		local width = schema.scalar.width
		local pad = limit - pos - width
		assert(pad >= 0 and pad < 8 and (pad == 0 or buffer.readbits(data, pos+width, pad) == 0), "Invalid unsigned scalar length or padding")
		if width == 16 then return {{n=1, buffer.readu16(data, HEADER)}} end
		return {{n=1, buffer.readbits(data, pos, width)}}
	end
	assert(count * schema.minBits <= limit - pos, "Truncated packet")
	if schema.fixedBits ~= nil then
		local expected = count * schema.fixedBits
		assert(buffer.len(data) == HEADER + math.ceil(expected / 8), "Invalid fixed packet length")
		local padding = limit - pos - expected
		if padding > 0 then assert(buffer.readbits(data, pos + expected, padding) == 0, "Nonzero padding") end
	end
	-- Exact length and padding are already verified for fixed schemas.
	if schema.scalar then
		local width = schema.scalar.width
		local values = table.create(count)
		if width == 16 then
			for i = 1, count do values[i] = {n = 1, buffer.readu16(data, 6 + i * 2)} end
		else
			for i = 1, count do
				values[i] = {n = 1, buffer.readbits(data, pos, width)}
				pos += width
			end
		end
		return values
	end
	local rows = table.create(count)
	if schema.plan == false then
		local at = HEADER
		for i = 1, count do
			local x, y, z = buffer.readf32(data, at), buffer.readf32(data, at+4), buffer.readf32(data, at+8)
			assert(math.isfinite(x) and math.isfinite(y) and math.isfinite(z), "Nonfinite Vector3")
			rows[i] = {n = 1, vector.create(x, y, z)}
			at += 12
		end
		return rows
	elseif schema.plan then
		for i = 1, count do
			local row: any = table.create(schema.count)
			row.n = schema.count
			for j, op in schema.plan do
				local at = pos + op.offset
				if op.read then
					local value = op.read(data, at / 8)
					assert(finite(value), "Nonfinite float")
					row[j] = value
				else
					local raw = buffer.readbits(data, at, op.width)
					if op.boolean then row[j] = raw ~= 0
					elseif op.bias then
						assert(raw <= op.max, "Invalid range encoding")
						row[j] = raw + op.bias
					elseif op.sign and raw >= op.sign then row[j] = raw - op.modulus
					else row[j] = raw end
				end
			end
			rows[i] = row
			pos += schema.fixedBits
		end
	else
		local scratch = if schema.needsScratch and schema.plan ~= false then buffer.create(8) else nil
		for i = 1, count do
			local row: any = table.create(schema.count)
			row.n = schema.count
			for j = 1, schema.count do row[j], pos = readField(data, pos, limit, schema.fields[j], scratch) end
			rows[i] = row
		end
	end
	local remaining = limit - pos
	assert(remaining >= 0 and remaining < 8, "Unexpected trailing bytes")
	if remaining > 0 then assert(buffer.readbits(data, pos, remaining) == 0, "Nonzero padding") end
	return rows
end
return table.freeze(Binary)
