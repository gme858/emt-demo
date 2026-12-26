/* Anglų kalba: isvaizda.tekstai.js vertimas */
KALBA.add('en', {
  isv: {
    tab: 'Appearance', title: 'Team appearance', note: 'The logo and colours apply to everyone in the team and in all modules.', off: 'Changing the appearance is not enabled in this environment yet.',
    logo: 'Logo', logoNote: 'Shown in the top bar and on the sign-in page. PNG, SVG, JPG or WebP up to 5 MB; empty margins are cropped.', upload: 'Upload logo', replace: 'Upload another', remove: 'Remove', noLogo: 'No logo', logoAlt: 'Uploaded logo',
    plate: 'White background behind the logo', plateNote: 'Turn this off if the logo is light and made for a dark background.',
    colors: 'Colours', brand: 'Main colour', brandNote: 'Buttons, links, selected items.', bar: 'Bar colour', barNote: 'Top bar and sign-in page.', hex: 'Colour code', neutral: 'Neutral', fromLogo: 'From the logo', use: 'Choose colour {c}',
    semantic: 'Warning colours (red, yellow, green) always stay the same.',
    shifted: 'This colour is hard to read on white, so a darker shade will be used for links and lines. Buttons will keep the exact colour.', dangerous: 'Red buttons look like warnings and delete buttons. Consider another main colour and keep red for the bar.',
    preview: 'Preview', light: 'Light theme', dark: 'Dark theme', sample: { title: 'Missions', main: 'New mission', other: 'Edit', name: 'Exercise “Storm”', text: '14 September, 24 people', link: 'Open mission', good: 'Valid', soon: 'Expiring', bad: '2 missing', chosen: 'Selected day' },
    save: 'Save for the whole team', reset: 'Restore neutral', undo: 'Discard changes', unsaved: 'You have unsaved changes.', saved: 'Team appearance changed.',
    badFile: 'This file could not be opened. Upload a PNG, SVG, JPG or WebP image.', bigFile: 'The file is too large. Upload up to 5 MB.', badHex: 'The colour code must look like this: #1f7fbf.', parts: { colors: 'colours', logo: 'logo' },
    theme: 'Light or dark theme', themeNote: 'Applies only to you, on all your devices.', themes: { light: ['Light', 'Best in daylight and outdoors.'], dark: ['Dark', 'Less glare at night.'], auto: ['Same as device', 'Follows the setting of your phone or computer.'] },
  },
  ask: { look: ['Change the team appearance?', 'Everyone in the team will see the new logo and colours immediately.', 'Yes, change'], lookOff: ['Restore the neutral appearance?', 'The team colours and logo will be removed for everyone. You would have to upload the logo again later.', 'Yes, restore'] },
  log: { look: 'team appearance changed ({parts})' },
  errors: { bad_look: 'The logo or colour is not suitable. Choose another.' },
});
