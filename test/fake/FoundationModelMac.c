/* The C ABI of ext/FoundationModelMac without a model. A session replies to
 * "<command> <text>" by the command:
 *   echo   the text
 *   spec   the spec, or "none"
 *   turns  "<instructions>|<prompts so far>|<timeout_ms>"
 *   wait   the text, on the third poll
 *   fail   an error of the model, late an elapsed timeout, reject a refused start
 *   live   the number of sessions that are not freed
 * FAKE_UNAVAILABLE is the reason that the model is not available. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
  char *instructions;
  char *reply;
  int turns;
  int polls;
  int32_t status;
} session;

static int live = 0;

char *
fmm_availability_check(void)
{
  const char *reason = getenv("FAKE_UNAVAILABLE");
  return reason && *reason ? strdup(reason) : NULL;
}

void *
fmm_session_new(const char *instructions)
{
  session *s = calloc(1, sizeof(session));
  s->instructions = strdup(instructions ? instructions : "none");
  live++;
  return s;
}

void
fmm_session_free(void *handle)
{
  session *s = handle;
  free(s->instructions);
  free(s->reply);
  free(s);
  live--;
}

int32_t
fmm_session_start(void *handle, const char *prompt, const char *spec, int64_t timeout_ms, char **error_out)
{
  session *s = handle;
  const char *space = strchr(prompt, ' ');
  const char *text = space ? space + 1 : "";
  size_t length = space ? (size_t)(space - prompt) : strlen(prompt);
  char buffer[256];
#define COMMAND(name) (length == strlen(name) && strncmp(prompt, name, length) == 0)

  *error_out = NULL;
  if (COMMAND("reject")) {
    *error_out = strdup(text);
    return 1;
  }
  s->turns++;
  s->polls = COMMAND("wait") ? 2 : 0;
  s->status = COMMAND("fail") ? 1 : COMMAND("late") ? 2 : 0;
  if (COMMAND("spec")) text = spec ? spec : "none";
  if (COMMAND("turns")) {
    snprintf(buffer, sizeof(buffer), "%s|%d|%lld", s->instructions, s->turns, (long long)timeout_ms);
    text = buffer;
  }
  if (COMMAND("live")) {
    snprintf(buffer, sizeof(buffer), "%d", live);
    text = buffer;
  }
  free(s->reply);
  s->reply = strdup(text);
  return 0;
}

int32_t
fmm_session_poll(void *handle, char **text_out)
{
  session *s = handle;
  *text_out = NULL;
  if (s->reply == NULL) {
    *text_out = strdup("polled without a call in progress");
    return 1;
  }
  if (s->polls-- > 0) return 3;
  *text_out = s->reply;
  s->reply = NULL;
  return s->status;
}
