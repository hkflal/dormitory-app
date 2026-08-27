function escapeCsvValue(value) {
  const text = String(value ?? '');
  const formulaSafe = /^[=+\-@]/.test(text) ? `'${text}` : text;
  return `"${formulaSafe.replace(/"/g, '""')}"`;
}

function createHumanReadableCsv(headers, rows) {
  const headerLine = headers.map(escapeCsvValue).join(',');
  const body = rows.map((row) => row.map(escapeCsvValue).join(',')).join('\n');
  return `\uFEFF${headerLine}\n${body}`;
}

module.exports = { createHumanReadableCsv, escapeCsvValue };
