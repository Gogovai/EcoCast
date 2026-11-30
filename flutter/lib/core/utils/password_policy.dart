const minimumPasswordLength = 15;
const passwordLengthHint = 'At least $minimumPasswordLength characters';
const passwordLengthError = 'Password must be at least $minimumPasswordLength characters';

bool meetsPasswordLength(String password) => password.runes.length >= minimumPasswordLength;
