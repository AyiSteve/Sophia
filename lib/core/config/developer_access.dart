/// Purpose: Decide who counts as a Sophie *builder* (developer/admin) and may
/// open the hidden Developer · Debug screen. Regular end users never see it.
/// Responsibilities: hold the allowlist of developer accounts; expose a single
/// predicate the UI gates on. MVP uses an email allowlist (no backend needed);
/// when the backend lands, swap this for Firebase custom claims / a role check.
/// Dependencies: none (pure).
library;

/// Accounts allowed to view developer mode. Add a builder's Google/Firebase
/// email here (lowercase) to grant them access. Keep this list small.
const Set<String> kDeveloperEmails = {
  'gong.wenyisteve@gmail.com',
  'steveng.gwy@gmail.com',
};

/// True when [email] belongs to a Sophie builder. Case-insensitive; never true
/// for a null/empty email (signed-out or anonymous users).
bool isDeveloperEmail(String? email) {
  if (email == null || email.isEmpty) return false;
  return kDeveloperEmails.contains(email.trim().toLowerCase());
}
