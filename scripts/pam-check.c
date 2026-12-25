/* Runs one PAM login check (auth + account) for a service and user, asking for
 * the password on the terminal. Opens no session. */
#include <security/pam_appl.h>
#include <security/pam_misc.h>
#include <stdio.h>

int
main (int argc, char **argv)
{
  struct pam_conv conv = { misc_conv, NULL };
  pam_handle_t *h = NULL;
  int r;

  if (argc != 3 || pam_start (argv[1], argv[2], &conv, &h) != PAM_SUCCESS)
    return 2;
  r = pam_authenticate (h, 0);
  if (r == PAM_SUCCESS)
    r = pam_acct_mgmt (h, 0);
  printf ("%s\n", r == PAM_SUCCESS ? "ACCEPTED" : "REFUSED");
  pam_end (h, r);
  return r == PAM_SUCCESS ? 0 : 1;
}
