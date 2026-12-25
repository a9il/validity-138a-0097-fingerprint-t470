/* Opens the fingerprint sensor once with the locally built driver, closes it,
 * and reports the result. No enrolling, verifying or deleting. The driver's
 * open itself pairs a blank sensor and uploads missing firmware. */
#include <libfprint/fprint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int
main (void)
{
  g_autoptr(GError) error = NULL;
  g_autoptr(FpContext) ctx = NULL;
  GPtrArray *devs;
  FpDevice *dev = NULL;

  setenv ("G_MESSAGES_DEBUG", "all", 0);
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
  if (!fp_device_open_sync (dev, NULL, &error))
    {
      printf ("RESULT: open stopped: %s\n", error->message);
      return 1;
    }
  printf ("RESULT: sensor opened normally\n");
  if (!fp_device_close_sync (dev, NULL, &error))
    {
      printf ("Close failed: %s\n", error->message);
      return 1;
    }
  return 0;
}
