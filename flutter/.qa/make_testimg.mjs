// Creates a tiny valid PNG for file-chooser upload tests.
import { writeFileSync } from 'node:fs';

const b64 =
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
writeFileSync(new URL('./test_cover.png', import.meta.url), Buffer.from(b64, 'base64'));
console.log('wrote test_cover.png');
