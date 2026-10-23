const fs = require('node:fs');
const path = require('node:path');

const loginPath = path.join(__dirname, '..', 'pages', 'login.js');
const authPath = path.join(__dirname, '..', 'contexts', 'AuthContext.js');
const loginSource = fs.readFileSync(loginPath, 'utf8');
const authSource = fs.readFileSync(authPath, 'utf8');

const failures = [];

if (!authSource.includes("'account@hkflal.com'")) {
  failures.push('account@hkflal.com is missing from the admin allowlist');
}

const submitBlock = loginSource.match(
  /const handleSubmit = async \(e\) => \{([\s\S]*?)\n\s*\};/
);

if (!submitBlock) {
  failures.push('could not locate the login submit handler');
} else {
  const submitBody = submitBlock[1];
  if (/await login\(email, password\);[\s\S]*?getDefaultPage\(\)/.test(submitBody)) {
    failures.push('submit handler still redirects from stale currentUser state');
  }
  if (!submitBody.includes('auth/unauthorized-account')) {
    failures.push('submit handler has no explicit unauthorized-account path');
  }
  if (!submitBody.includes('auth/invalid-credential')) {
    failures.push('submit handler does not explain auth/invalid-credential');
  }
}

if (failures.length > 0) {
  console.error('LOGIN_FLOW_QA_FAIL');
  for (const failure of failures) console.error(`- ${failure}`);
  process.exit(1);
}

console.log('LOGIN_FLOW_QA_PASS');
