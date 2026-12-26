/* Anglų kalba: anketa.tekstai.js vertimas */
KALBA.add('en', { ank: {
  title: 'Member questionnaire', open: 'Open questionnaire', empty: 'not answered',
  states: { draft: 'being filled in', sent: 'waiting to be checked', back: 'returned for correction', ok: 'accepted' }, notYet: 'The questionnaire is filled in from the “{name}” stage onwards.', waiting: 'Waiting to be checked: questionnaire', fillsNow: 'The candidate is still filling in the questionnaire on their page. You will see the answers once they submit it.',
  checked: 'Accepted {date}', health: 'Health data', healthHidden: 'This part is visible only to people with the “Member health” permission.', healthShow: 'Show health data', healthLog: 'Opening will be recorded in the log.', none: 'This member has not filled in the full questionnaire in the system.',
  accept: 'Accept questionnaire', acceptBack: 'Return', comment: 'Note to the candidate (required when returning)',
  me: {
    any: 'Sections: {n}. Fill them in any order and stop whenever you like: your answers are saved.', ready1: 'Completed: {n} of {all}', prep: 'Have these ready', partOk: 'Completed, you can change it', partBad: 'An answer needs correcting', partLeft: 'Still to answer: {n}', partNone: 'Not filled in yet', partFree: 'Optional, but please look through it', unsent: 'The questionnaire changes have not been submitted yet.',
    states: { draft: 'not submitted yet', sent: 'being checked', back: 'needs correction', ok: 'accepted' }, about: 'Question sections: {n}. You do not have to fill it in all at once; your answers are saved.', fill: 'Fill in questionnaire', change: 'Change questionnaire',
    step: 'Section {n} of {all}', next: 'Save and continue', nextSent: 'Next', choose: 'Choose', optional: 'optional',
    healthNote: 'Answers in this section are visible only to the medical lead, the team leader and the deputy. The person running the selection does not see them.', sentNote: 'The questionnaire has already been submitted. Changes will take effect only when you press “Submit questionnaire” in the last section.',
    last: 'Check and submit', lack: 'Still to answer or correct:', ready: 'All required questions have been answered.', agree: 'I confirm', send: 'Submit questionnaire', needAgree: 'To submit, tick the confirmation.', sent: 'Questionnaire submitted',
  },
  set: {
    prep: 'What to have ready before filling it in (seen by the candidate)', when: 'When to show the question', always: 'Always', whenIs: 'When “{q}” is answered “{v}”',
    title: 'Member questionnaire', text: 'Questions the candidate answers on their page. Answers in the health sections are visible only to people with the “Member health” permission.', stage: 'Filled in from which stage', off: 'No questionnaire', consent: 'Confirmation the candidate ticks', part: 'Section name', health: 'Health data', questions: 'Questions: {n}', addPart: 'Add section', addQuestion: 'Add question',
    label: 'Question', note: 'Explanation', type: 'Type of answer', types: { text: 'Short text', long: 'Long text', date: 'Date', number: 'Number', select: 'One from a list', multi: 'Several from a list' }, options: 'Possible answers, one per line', must: 'Required', map: 'On becoming a member, entered on the card as', noMap: 'Stays only in the questionnaire', stageBusy: 'The member questionnaire is filled in from this stage. Choose another stage for it first.',
  },
}, errors: {
  too_long: 'The answer is too long.', bad_date: 'Check the date.', bad_number: 'Enter a number, for example 180.', form_lack: 'Answer all the required questions.', no_form: 'The questionnaire has not been submitted yet.', need_field: 'Answer this question.',
  bad_form: 'Enter names for all sections and questions, and at least one possible answer for each list.', bad_map: 'The same field on the member card can be filled by only one question.',
} });
