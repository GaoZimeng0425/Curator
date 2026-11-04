// u7: extension-local lint config, independent from the Swift gates (cicd gate D).
import tseslint from 'typescript-eslint';

export default tseslint.config(
  { ignores: ['.output/**', '.wxt/**', 'coverage/**', 'node_modules/**'] },
  ...tseslint.configs.recommended,
  {
    rules: {
      // Log hygiene (security design): nothing from the extension goes to the
      // console — the pairing token must never be logged or shipped anywhere.
      'no-console': 'error',
      '@typescript-eslint/no-unused-vars': ['error', { argsIgnorePattern: '^_' }],
    },
  },
);
