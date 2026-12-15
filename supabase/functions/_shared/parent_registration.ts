/**
 * A new parent login is public, but it must not exist until the school
 * registry confirms at least one child. An existing account that presents
 * its password may refresh its profile without another child.
 */
export function blockUnverifiedParentSignup(
  hasExistingAccount: boolean,
  verifiedChildCount: number,
): string | null {
  if (hasExistingAccount || verifiedChildCount > 0) return null;
  return "A student id and matching date of birth are required.";
}
