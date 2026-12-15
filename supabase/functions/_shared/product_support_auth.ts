// Support tickets name a school. That name is trusted only when the caller
// is signed in to that school. A public login-help note may describe a
// school, but it does not carry a school id.

export const LOGIN_ACCESS_REQUEST = "Login / access problem";

export type SupportCaller = {
  userId: string;
  username: string;
  role: string;
  schoolId: string;
};

export type RegisteredSchool = {
  id: string;
  name: string;
  city: string;
  campuses: string[];
};

export type BoundSchool = {
  schoolId: string;
  schoolName: string;
  city: string;
  campus: string;
  schoolVerified: boolean;
  submittedBy: string;
};

export type SupportAuthError = {
  error: string;
  status: number;
};

function upper(value: string): string {
  return value.trim().toUpperCase();
}

function matchCampus(claimed: string, campuses: string[]): string {
  const want = claimed.trim().toLowerCase();
  if (!want) return "";
  const found = campuses.find((campus) => campus.trim().toLowerCase() === want);
  return found ? found.trim() : "";
}

/**
 * Binds the school on a support ticket.
 * [claimedSchoolId] is never stored. A signed-in caller is bound to the
 * registry row for their own school. Everyone else may send only a login
 * problem, and that ticket has no school id.
 */
export function bindSupportSchool(input: {
  requestType: string;
  claimedSchoolId: string;
  claimedSchoolName: string;
  claimedCity: string;
  claimedCampus: string;
  caller: SupportCaller | null;
  school: RegisteredSchool | null;
}): BoundSchool | SupportAuthError {
  const caller = input.caller;
  const signedInSchool = caller != null && caller.schoolId.trim().length > 0;
  if (!signedInSchool) {
    if (input.requestType !== LOGIN_ACCESS_REQUEST) {
      return { error: "Sign in to send this request.", status: 401 };
    }
    return {
      schoolId: "",
      schoolName: input.claimedSchoolName,
      city: input.claimedCity,
      campus: input.claimedCampus.trim(),
      schoolVerified: false,
      submittedBy: "",
    };
  }
  const school = input.school;
  const callerSchool = upper(caller.schoolId);
  if (!school || upper(school.id) !== callerSchool) {
    return {
      error: "This account is not linked to a registered school.",
      status: 403,
    };
  }
  return {
    schoolId: upper(school.id),
    schoolName: school.name.trim() || upper(school.id),
    city: school.city.trim(),
    campus: matchCampus(input.claimedCampus, school.campuses),
    schoolVerified: true,
    submittedBy: caller.username.trim() || caller.userId,
  };
}
