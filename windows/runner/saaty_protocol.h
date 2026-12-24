#ifndef RUNNER_SAATY_PROTOCOL_H_
#define RUNNER_SAATY_PROTOCOL_H_

namespace saaty {

// Registers HKCU\Software\Classes\saaty for the current user, pointing at this
// executable. Runs synchronously on every start, needs no administrator
// rights, and is best effort: a failure never blocks startup. Returns true
// when the protocol key was written.
bool RegisterSaatyProtocol();

}  // namespace saaty

#endif  // RUNNER_SAATY_PROTOCOL_H_
