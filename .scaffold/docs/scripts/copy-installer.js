/**
 * @file
 * Copy the development installer that the site serves at '/install.sh'.
 *
 * A build without RELEASE_VERSION, such as a local server or the development
 * site, serves the repository-root 'install.sh' of the commit it was built
 * from. A release build serves no installer: getscaffold.dev serves the
 * 'install.sh' attached to the latest GitHub release.
 */

const fs = require('node:fs');
const path = require('node:path');

const ROOT_DIR = path.resolve(__dirname, '..', '..', '..');

const STATIC_DIR = path.resolve(__dirname, '..', 'static');

const DEV_INSTALLER = path.join(ROOT_DIR, 'install.sh');

const TARGET = 'install.sh';

// Removes the copy in a release build, so one left by an earlier
// development build never ships to getscaffold.dev.
const copyInstaller = (releaseVersion, staticDir = STATIC_DIR) => {
  const destination = path.join(staticDir, TARGET);

  if (releaseVersion) {
    fs.rmSync(destination, { force: true });

    return null;
  }

  fs.copyFileSync(DEV_INSTALLER, destination);

  return DEV_INSTALLER;
};

module.exports = { DEV_INSTALLER, STATIC_DIR, copyInstaller };

/* istanbul ignore next */
if (require.main === module) {
  const source = copyInstaller(process.env.RELEASE_VERSION);
  console.log(source ? `Copied ${path.relative(ROOT_DIR, source)} to ${TARGET}.` : `Release build: removed ${TARGET}.`);
}
