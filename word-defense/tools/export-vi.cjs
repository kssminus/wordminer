const path = require('node:path');
const { writeLanguageContent } = require('./language-content.cjs');

// The editor plays Vietnamese directly. Release builds materialize the chosen
// language from the shared WordMiner sources into an isolated project.
const check = process.argv.includes('--check');
const course = writeLanguageContent('vi', path.resolve(__dirname, '..'), check);
console.log(`${check ? 'Verified' : 'Prepared'} ${course.entries.length} Vietnamese words, ${course.stages.length} vocabulary units and ${course.entries.length} recordings at ${course.speed}×.`);
