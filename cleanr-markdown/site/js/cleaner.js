export const TRANSFORMS = [
  { key: "comments", id: "remove-comments" },
  { key: "trailing", id: "remove-trailing-space" },
  { key: "tabs", id: "tabs-to-spaces" },
  { key: "lineEndings", id: "normalize-line-endings" },
  { key: "blankLines", id: "collapse-blank-lines" },
  { key: "trimBlank", id: "trim-blank-edges" },
  { key: "listMarkers", id: "normalize-list-markers" },
  { key: "headings", id: "headings-to-atx" },
  { key: "headingMarkers", id: "remove-heading-markers" },
  { key: "zeroWidth", id: "remove-zero-width" },
  { key: "emptyLinks", id: "remove-empty-links" },
  { key: "multipleSpaces", id: "collapse-multiple-spaces" }
];

const DEFAULT_OPTIONS = Object.fromEntries(TRANSFORMS.map((item) => [item.key, true]));

const FENCE_OPEN = /^( {0,3})(`{3,}|~{3,})/;
const FENCE_CLOSE = /^( {0,3})(`{3,}|~{3,})[ \t]*$/;
const SETEXT_UNDERLINE = /^( {0,3})(=+|-+)[ \t]*$/;
const ATX_HEADING = /^ {0,3}#{1,6}(\s|$)/;
const ATX_MARKER = /^( {0,3})(#{1,6})( +)(.*)$/;
const TRAILING_SPACE = /[ \t]+$/;
const ZERO_WIDTH = /[\u200B\u200C\u200D\uFEFF]/g;

export function cleanMarkdown(text, options = {}) {
  const opts = { ...DEFAULT_OPTIONS };
  for (const item of TRANSFORMS) {
    if (options[item.key] !== undefined) {
      opts[item.key] = Boolean(options[item.key]);
    }
  }
  const removed = { count: 0 };
  let value = typeof text === "string" ? text : String(text ?? "");

  if (opts.lineEndings) {
    value = normalizeLineEndings(value, removed);
  }
  if (opts.zeroWidth) {
    value = stripZeroWidth(value, removed);
  }

  const lines = buildLines(value);

  if (opts.comments) {
    removeComments(lines, removed);
  }
  if (opts.multipleSpaces) {
    collapseSpaces(lines, removed);
  }
  if (opts.emptyLinks) {
    removeEmptyLinks(lines, removed);
  }
  if (opts.listMarkers) {
    normalizeListMarkers(lines, removed);
  }
  if (opts.headings) {
    convertHeadings(lines, removed);
  }
  if (opts.headingMarkers) {
    removeHeadingMarkers(lines, removed);
  }
  if (opts.blankLines) {
    collapseBlankLines(lines, removed);
  }
  if (opts.trimBlank) {
    trimBlankEdges(lines, removed);
  }
  if (opts.trailing) {
    trimTrailing(lines, removed);
  }

  value = joinLines(lines);

  if (opts.tabs) {
    value = expandTabs(value, removed);
  }

  return { text: value, removed: removed.count };
}

function normalizeLineEndings(text, removed) {
  let count = 0;
  const out = text.replace(/\r\n?/g, () => {
    count += 1;
    return "\n";
  });
  removed.count += count;
  return out;
}

function stripZeroWidth(text, removed) {
  let count = 0;
  const out = text.replace(ZERO_WIDTH, () => {
    count += 1;
    return "";
  });
  removed.count += count;
  return out;
}

function expandTabs(text, removed) {
  let count = 0;
  const out = text.replace(/\t/g, () => {
    count += 1;
    return "    ";
  });
  removed.count += count;
  return out;
}

function splitLines(text) {
  const lines = [];
  let current = "";
  for (let index = 0; index < text.length; index += 1) {
    const char = text[index];
    if (char === "\n") {
      lines.push(current);
      current = "";
    } else {
      current += char;
    }
  }
  lines.push(current);
  return lines;
}

function joinLines(lines) {
  return lines.map(lineText).join("\n");
}

function lineText(line) {
  return line.parts.map((part) => part.text).join("");
}

function markFences(lines) {
  const fenced = [];
  let open = null;
  for (const line of lines) {
    if (open === null) {
      const match = FENCE_OPEN.exec(line);
      if (match) {
        open = { char: match[2][0], length: match[2].length };
        fenced.push(true);
        continue;
      }
      fenced.push(false);
      continue;
    }
    fenced.push(true);
    const match = FENCE_CLOSE.exec(line);
    if (match && match[2][0] === open.char && match[2].length >= open.length) {
      open = null;
    }
  }
  return fenced;
}

function buildLines(text) {
  const raw = splitLines(text);
  const fenced = markFences(raw);
  return raw.map((line, index) => ({
    fenced: fenced[index],
    parts: fenced[index] ? [{ protected: true, text: line }] : splitInline(line)
  }));
}

function splitInline(line) {
  const parts = [];
  let plain = "";
  let index = 0;
  while (index < line.length) {
    if (line[index] !== "`") {
      plain += line[index];
      index += 1;
      continue;
    }
    let size = 1;
    while (line[index + size] === "`") {
      size += 1;
    }
    const closing = findBacktickRun(line, index + size, size);
    if (closing === -1) {
      plain += line.slice(index, index + size);
      index += size;
      continue;
    }
    if (plain !== "") {
      parts.push({ protected: false, text: plain });
      plain = "";
    }
    parts.push({ protected: true, text: line.slice(index, closing + size) });
    index = closing + size;
  }
  if (plain !== "") {
    parts.push({ protected: false, text: plain });
  }
  return parts;
}

function findBacktickRun(line, from, size) {
  let index = from;
  while (index < line.length) {
    if (line[index] !== "`") {
      index += 1;
      continue;
    }
    let run = 1;
    while (line[index + run] === "`") {
      run += 1;
    }
    if (run === size) {
      return index;
    }
    index += run;
  }
  return -1;
}

function protectedFlags(line) {
  const flags = new Array(lineText(line).length).fill(false);
  let offset = 0;
  for (const part of line.parts) {
    if (part.protected) {
      flags.fill(true, offset, offset + part.text.length);
    }
    offset += part.text.length;
  }
  return flags;
}

function isUnprotected(flags, start, end) {
  for (let index = start; index < end; index += 1) {
    if (flags[index]) {
      return false;
    }
  }
  return true;
}

function findUnprotected(text, flags, needle, from) {
  let index = text.indexOf(needle, from);
  while (index !== -1) {
    if (isUnprotected(flags, index, index + needle.length)) {
      return index;
    }
    index = text.indexOf(needle, index + 1);
  }
  return -1;
}

function cutRanges(parts, ranges) {
  const result = [];
  let offset = 0;
  for (const part of parts) {
    const start = offset;
    const end = offset + part.text.length;
    offset = end;
    const pieces = [];
    let cursor = start;
    for (const range of ranges) {
      if (range[1] <= start || range[0] >= end) {
        continue;
      }
      if (range[0] > cursor) {
        pieces.push(part.text.slice(cursor - start, range[0] - start));
      }
      cursor = Math.max(cursor, range[1]);
    }
    if (cursor < end) {
      pieces.push(part.text.slice(cursor - start, end - start));
    }
    const text = pieces.join("");
    if (text !== "") {
      result.push({ protected: part.protected, text });
    }
  }
  return result;
}

function removeComments(lines, removed) {
  const result = [];
  let index = 0;
  while (index < lines.length) {
    const line = lines[index];
    if (line.fenced) {
      result.push(line);
      index += 1;
      continue;
    }
    const text = lineText(line);
    const flags = protectedFlags(line);
    const opening = findUnprotected(text, flags, "<!--", 0);
    if (opening === -1) {
      result.push(line);
      index += 1;
      continue;
    }
    const closing = findCommentEnd(lines, index, opening + 4);
    if (closing === null) {
      result.push(line);
      index += 1;
      continue;
    }
    if (closing.line === index) {
      line.parts = cutRanges(line.parts, [[opening, closing.index + 3]]);
      removed.count += closing.index + 3 - opening;
      result.push(line);
      index += 1;
      continue;
    }
    const fullLength = lineText(line).length;
    line.parts = cutRanges(line.parts, [[opening, fullLength]]);
    removed.count += fullLength - opening;
    result.push(line);
    for (let middle = index + 1; middle < closing.line; middle += 1) {
      removed.count += lineText(lines[middle]).length + 1;
    }
    const endLine = lines[closing.line];
    endLine.parts = cutRanges(endLine.parts, [[0, closing.index + 3]]);
    removed.count += closing.index + 3;
    result.push(endLine);
    index = closing.line + 1;
  }
  lines.length = 0;
  lines.push(...result);
}

function findCommentEnd(lines, lineIndex, from) {
  const line = lines[lineIndex];
  const text = lineText(line);
  const flags = protectedFlags(line);
  const sameLine = findUnprotected(text, flags, "-->", from);
  if (sameLine !== -1) {
    return { line: lineIndex, index: sameLine };
  }
  for (let index = lineIndex + 1; index < lines.length; index += 1) {
    if (lines[index].fenced) {
      continue;
    }
    const other = lineText(lines[index]);
    const otherFlags = protectedFlags(lines[index]);
    const found = findUnprotected(other, otherFlags, "-->", 0);
    if (found !== -1) {
      return { line: index, index: found };
    }
  }
  return null;
}

function collapseSpaces(lines, removed) {
  for (const line of lines) {
    if (line.fenced) {
      continue;
    }
    for (const part of line.parts) {
      if (part.protected) {
        continue;
      }
      part.text = part.text.replace(/ {2,}/g, (match) => {
        removed.count += match.length - 1;
        return " ";
      });
    }
  }
}

function removeEmptyLinks(lines, removed) {
  for (const line of lines) {
    if (line.fenced) {
      continue;
    }
    const text = lineText(line);
    const flags = protectedFlags(line);
    const ranges = [];
    let index = 0;
    while (index < text.length) {
      const closing = text.indexOf("]", index);
      if (closing === -1) {
        break;
      }
      const opening = text.lastIndexOf("[", closing);
      if (opening === -1 || text.slice(opening + 1, closing).includes("[")) {
        index = closing + 1;
        continue;
      }
      if (opening > 0 && text[opening - 1] === "!") {
        index = closing + 1;
        continue;
      }
      if (text[closing + 1] !== "(") {
        index = closing + 1;
        continue;
      }
      const end = text.indexOf(")", closing + 2);
      if (end === -1) {
        index = closing + 1;
        continue;
      }
      const url = text.slice(closing + 2, end);
      const isImage = opening > 0 && text[opening - 1] === "!";
      if (!isImage && url.trim() === "" && isUnprotected(flags, opening, end + 1)) {
        ranges.push([opening, opening + 1]);
        ranges.push([closing, end + 1]);
        removed.count += 1 + (end + 1 - closing);
        index = end + 1;
        continue;
      }
      index = closing + 1;
    }
    if (ranges.length > 0) {
      line.parts = cutRanges(line.parts, ranges);
    }
  }
}

function normalizeListMarkers(lines, removed) {
  for (const line of lines) {
    if (line.fenced) {
      continue;
    }
    const first = line.parts[0];
    if (!first || first.protected) {
      continue;
    }
    if (first.text.startsWith("* ") || first.text.startsWith("+ ")) {
      first.text = "- " + first.text.slice(2);
      removed.count += 1;
    }
  }
}

function convertHeadings(lines, removed) {
  const result = [];
  for (let index = 0; index < lines.length; index += 1) {
    const line = lines[index];
    if (line.fenced) {
      result.push(line);
      continue;
    }
    const next = lines[index + 1];
    const underline = next && !next.fenced ? lineText(next) : null;
    const match = underline === null ? null : SETEXT_UNDERLINE.exec(underline);
    if (!match) {
      result.push(line);
      continue;
    }
    const title = lineText(line);
    if (title.trim() === "" || ATX_HEADING.test(title)) {
      result.push(line);
      continue;
    }
    const level = match[2].charAt(0) === "=" ? 1 : 2;
    const trimmed = title.trim();
    removed.count += title.length - trimmed.length + underline.length + 1;
    line.parts = [{ protected: false, text: "#".repeat(level) + " " + trimmed }];
    result.push(line);
    index += 1;
  }
  lines.length = 0;
  lines.push(...result);
}

function removeHeadingMarkers(lines, removed) {
  for (const line of lines) {
    if (line.fenced) {
      continue;
    }
    const text = lineText(line);
    const match = ATX_MARKER.exec(text);
    if (!match) {
      continue;
    }
    if (match[4].trim() === "") {
      continue;
    }
    const start = match[1].length;
    const end = match[1].length + match[2].length + match[3].length;
    line.parts = cutRanges(line.parts, [[start, end]]);
    removed.count += end - start;
  }
}

function collapseBlankLines(lines, removed) {
  const result = [];
  let previousBlank = false;
  for (const line of lines) {
    if (line.fenced) {
      result.push(line);
      previousBlank = false;
      continue;
    }
    const text = lineText(line);
    const blank = text.trim() === "";
    if (blank && previousBlank) {
      removed.count += text.length + 1;
      continue;
    }
    result.push(line);
    previousBlank = blank;
  }
  lines.length = 0;
  lines.push(...result);
}

function trimBlankEdges(lines, removed) {
  if (lines.length === 0) {
    return;
  }
  const lastIsNewline = lineText(lines[lines.length - 1]) === "";
  const limit = lastIsNewline ? lines.length - 1 : lines.length;
  let start = 0;
  while (start < limit && !lines[start].fenced && lineText(lines[start]).trim() === "") {
    start += 1;
  }
  let end = limit;
  while (end > start && !lines[end - 1].fenced && lineText(lines[end - 1]).trim() === "") {
    end -= 1;
  }
  const keptCount = end - start + (lines.length - limit);
  const droppedCount = lines.length - keptCount;
  if (droppedCount === 0) {
    return;
  }
  let count = 0;
  for (let index = 0; index < start; index += 1) {
    count += lineText(lines[index]).length;
  }
  for (let index = end; index < limit; index += 1) {
    count += lineText(lines[index]).length;
  }
  count += keptCount === 0 ? Math.max(0, droppedCount - 1) : droppedCount;
  removed.count += count;
  const result = lines.slice(start, end).concat(lines.slice(limit));
  lines.length = 0;
  lines.push(...result);
}

function trimTrailing(lines, removed) {
  for (const line of lines) {
    const parts = line.parts;
    if (parts.length === 0) {
      continue;
    }
    const last = parts[parts.length - 1];
    const trimmed = last.text.replace(TRAILING_SPACE, "");
    removed.count += last.text.length - trimmed.length;
    last.text = trimmed;
  }
}
