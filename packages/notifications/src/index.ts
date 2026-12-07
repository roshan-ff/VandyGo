/**
 * Channel adapters. M0 ships the interfaces and console adapters used in local dev
 * and tests. MSG91 (DLT templates) and SES adapters arrive in VG-011 / VG-067.
 */
export interface SmsMessage {
  to: string; // E.164
  /** DLT-registered template id; India requires one for every transactional SMS. */
  templateId: string;
  variables: Record<string, string>;
}

export interface EmailMessage {
  to: string;
  subject: string;
  text: string;
  html?: string;
}

export interface SmsSender {
  send(message: SmsMessage): Promise<{ providerMessageId: string }>;
}

export interface EmailSender {
  send(message: EmailMessage): Promise<{ providerMessageId: string }>;
}

/** Masks all but the last 4 digits so logs never hold full phone numbers. */
export function maskPhone(e164: string): string {
  return e164.length <= 4 ? '****' : `${'*'.repeat(e164.length - 4)}${e164.slice(-4)}`;
}

type Log = (line: string, data: Record<string, unknown>) => void;

export function consoleSmsSender(log: Log): SmsSender {
  let n = 0;
  return {
    async send(message) {
      const providerMessageId = `console-sms-${++n}`;
      // Variables (e.g. OTP codes) are shown in local dev only; this adapter is refused in production.
      log('sms (console)', {
        to: maskPhone(message.to),
        templateId: message.templateId,
        variables: message.variables,
      });
      return { providerMessageId };
    },
  };
}

export function consoleEmailSender(log: Log): EmailSender {
  let n = 0;
  return {
    async send(message) {
      const providerMessageId = `console-email-${++n}`;
      log('email (console)', { to: message.to, subject: message.subject });
      return { providerMessageId };
    },
  };
}
