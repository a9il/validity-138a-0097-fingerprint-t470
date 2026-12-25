/* Guided test with the locally built driver: enroll one finger, check that it
 * matches, check that other fingers do not, then delete the test print.
 * Debug output goes to the log file given as the first argument. */
#include <glib-unix.h>
#include <libfprint/fprint.h>
#include <stdio.h>
#include <string.h>

static FILE *logf_;
static GCancellable *cancel;

static GLogWriterOutput
log_writer (GLogLevelFlags level, const GLogField *f, gsize n, gpointer d)
{
  g_autofree char *s = g_log_writer_format_fields (level, f, n, FALSE);

  fprintf (logf_, "%s\n", s);
  fflush (logf_);
  return G_LOG_WRITER_HANDLED;
}

static gboolean
on_sigint (gpointer d)
{
  g_cancellable_cancel (cancel);
  return G_SOURCE_CONTINUE;
}

static void
on_progress (FpDevice *dev, gint done, FpPrint *p, gpointer d, GError *error)
{
  if (error)
    printf ("  Try again: %s\n", error->message);
  else
    printf ("  Scan %d of about %d done. Lift, then touch again.\n",
            done, fp_device_get_nr_enroll_stages (dev));
}

/* 1 = match, 0 = no match, -1 = error */
static int
check_finger (FpDevice *dev, FpPrint *print)
{
  for (int tries = 0; tries < 6; tries++)
    {
      g_autoptr(GError) error = NULL;
      gboolean match = FALSE;

      if (fp_device_verify_sync (dev, print, cancel, NULL, NULL, &match, NULL, &error))
        return match ? 1 : 0;
      printf ("  %s\n", error->message);
      if (error->domain != FP_DEVICE_RETRY)
        return -1;
      printf ("  Lift and touch again.\n");
    }
  return -1;
}

/* Typing the finger's code makes sure the prompt was read. */
static gboolean
confirm_finger (int no, int total, const char *finger, const char *code)
{
  char b[64];

  printf ("\nCHECK %d of %d: use your %s.\n", no, total, finger);
  for (;;)
    {
      if (g_cancellable_is_cancelled (cancel))
        return FALSE;
      printf ("Type %s and press Enter, then touch with that finger: ", code);
      if (!fgets (b, sizeof b, stdin))
        return FALSE;
      if (!g_ascii_strcasecmp (g_strstrip (b), code))
        return TRUE;
    }
}

int
main (int argc, char **argv)
{
  static const struct { const char *finger; const char *code; int want; } steps[] = {
    { "RIGHT INDEX (the enrolled finger)", "ri", 1 },
    { "LEFT INDEX", "li", 0 },
    { "RIGHT MIDDLE", "rm", 0 },
    { "RIGHT THUMB", "rt", 0 },
    { "LEFT THUMB", "lt", 0 },
    { "RIGHT INDEX (the enrolled finger)", "ri", 1 },
    { "LEFT MIDDLE", "lm", 0 },
    { "RIGHT RING", "rr", 0 },
    { "RIGHT INDEX (the enrolled finger)", "ri", 1 },
  };
  g_autoptr(FpContext) ctx = NULL;
  g_autoptr(FpPrint) print = NULL;
  g_autoptr(GError) error = NULL;
  GPtrArray *devs;
  FpDevice *dev = NULL;
  FpPrint *tmpl;
  int good = 0, false_match = 0, errors = 0;

  setvbuf (stdout, NULL, _IONBF, 0);
  if (argc < 2 || !(logf_ = fopen (argv[1], "w")))
    {
      printf ("Cannot open the log file.\n");
      return 2;
    }
  g_log_set_writer_func (log_writer, NULL, NULL);
  cancel = g_cancellable_new ();
  g_unix_signal_add (SIGINT, on_sigint, NULL);

  ctx = fp_context_new ();
  devs = fp_context_get_devices (ctx);
  for (guint i = 0; devs && i < devs->len; i++)
    if (!strcmp (fp_device_get_driver (g_ptr_array_index (devs, i)), "validity"))
      dev = g_ptr_array_index (devs, i);
  if (!dev)
    {
      printf ("RESULT: no supported sensor found\n");
      return 2;
    }
  if (!fp_device_open_sync (dev, cancel, &error))
    {
      printf ("RESULT: could not open the sensor: %s\n", error->message);
      return 2;
    }
  printf ("Sensor opened.\n\nENROLL: use your RIGHT INDEX finger. Touch, lift, and repeat.\n"
          "Shift the finger slightly each time. Touch it now.\n");

  tmpl = fp_print_new (dev);
  fp_print_set_finger (tmpl, FP_FINGER_RIGHT_INDEX);
  fp_print_set_username (tmpl, "finger-test");
  print = fp_device_enroll_sync (dev, tmpl, cancel, on_progress, NULL, &error);
  if (!print)
    {
      printf ("RESULT: enrolling failed: %s\n", error->message);
      g_clear_error (&error);
      fp_device_close_sync (dev, NULL, NULL);
      return 1;
    }
  g_object_ref_sink (print);
  printf ("Enrolled.\n");

  for (guint i = 0; i < G_N_ELEMENTS (steps); i++)
    {
      int r;

      if (g_cancellable_is_cancelled (cancel))
        {
          errors++;
          break;
        }
      if (!confirm_finger (i + 1, G_N_ELEMENTS (steps), steps[i].finger, steps[i].code))
        {
          errors++;
          break;
        }
      r = check_finger (dev, print);
      printf ("  -> %s\n", r == 1 ? "MATCH" : r == 0 ? "NO MATCH" : "ERROR");
      if (r >= 0 && r != steps[i].want)
        printf ("     (not as expected)\n");
      if (r < 0)
        errors++;
      else if (r == steps[i].want)
        good++;
      else if (r == 1)
        false_match++;
    }

  if (fp_device_delete_print_sync (dev, print, NULL, &error))
    printf ("\nTest fingerprint deleted from the sensor.\n");
  else
    printf ("\nCould not delete the test fingerprint: %s\n", error->message);
  g_clear_error (&error);
  if (!fp_device_close_sync (dev, NULL, &error))
    printf ("Close failed: %s\n", error->message);

  printf ("RESULT: %d of %d checks as expected, %d wrong finger(s) accepted, %d error(s)\n",
          good, (int) G_N_ELEMENTS (steps), false_match, errors);
  return good == G_N_ELEMENTS (steps) ? 0 : 1;
}
