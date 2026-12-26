/* Anglų kalba: pradzia.tekstai.js vertimas. Daugiskaita: [1 box, 2 boxes]. */
KALBA.add('en', {
  sit: {
    edit: 'Edit', done: 'Done', editTitle: 'What is shown and in which order', editNote: 'You only change your own page. Nothing changes for others.', up: 'Move up: {name}', down: 'Move down: {name}', reset: 'Restore the original order',
    open: 'Open module', openMission: 'Open mission', openBadge: 'Open ID badge', others: 'Other applications', allHidden: 'All modules are hidden. Turn them on with the “Edit” button.',
    views: { sit: 'Situation', mis: 'Mission', day: 'Day' }, viewsAria: 'Home page view', tripsAria: 'Which mission or exercise is shown', tripsQ: '{n} in progress. Showing:', firstQ: 'What opens after signing in',
    mine: 'My information', old: 'Could not get the latest data, showing earlier data.',
    cannot: 'We could not deploy today', can: 'We could deploy today', canWhy: 'According to the system, there are enough people and the boxes have been checked.', partly: 'No obstacles in the modules you can see', away: '{stage}', awayWhy: '“{name}” is already under way.', today: 'What matters today',
    dashed: 'A dashed line shows what is still missing.', hiddenToo: 'Hidden modules: {list}.',
    each: 'One icon stands for {n}.',
    people: ['{n} person', '{n} people'], boxesOf: ['{n} box', '{n} boxes'],
    path: {
      stages: { pranesimas: ['Alert', 'Can we deploy'], mobilizacija: ['Mobilisation', 'What is still missing before departure'], vykimas: ['Travel', 'What matters on the way'], atvykimas: ['Arrival', 'What matters on arrival'], veikla: ['Operations', 'What matters while working'], perdavimas: ['Handover', 'What matters when handing over'], grizimas: ['Return', 'What matters on the way back'], po: ['After the mission', 'What matters at home'] },
      none: 'There are no missions right now', noneText: 'When there is a mission or exercise, you will see its path here, from alert to return.', all: 'All missions', aria: 'Mission stages',
      now: 'Current stage', nowFrom: 'Current stage, started {date}', past: 'Stage completed', next: 'Stage not started yet', go: 'Departure {date}', noGo: 'Departure time not set yet.',
      left: ['{n} day left', '{n} days left'], today: 'Departure today', late: 'Departure is late', of: '{n} of {all}', stageOf: 'Stage {n} of {all}', open: 'Open', openOf: 'Open: {name}',
      hidden: 'The modules for this stage are hidden or you cannot see them.', side: 'Not mission-related', noSide: 'Nothing is shown here.',
      answered: 'Members who have answered whether they can deploy.', notice: 'Alert received {date}', docs: 'Travel document tasks done.', noDocs: 'The list of travel document tasks is still empty.', arrival: 'Arrival tasks done.', noArrival: 'The list of arrival tasks is still empty.',
      legs: 'Travel legs completed.', noLegs: 'No travel plan entered yet.', cargo: 'Mission boxes received on site.', noCargo: 'No boxes assigned to the mission yet.', ok: 'Selected people whose documents allow them to deploy.', noPicks: 'No people selected yet.',
      work: 'Clinic, outings and daily tasks on the mission page.', hand: 'Handover of patients and work to local services.', back: 'Journey home and care for the people.', check: 'Check the returning boxes and shortages.', leave: 'Decide what stays on site and what comes back.', report: 'Reports and lessons learned.', costs: 'Mission costs and purchases.',
    },
    day: {
      wait: ['{n} task waiting today', '{n} tasks waiting today'], allDone: 'Everything is done for today', nothing: 'No tasks today', note: 'Choose a day. Each square is one task, a red one is overdue.', lateN: ['{n} overdue', '{n} overdue'], aria: 'The next 14 days',
      today: 'Today', tomorrow: 'Tomorrow', goTag: 'Departure', cargoTag: 'Cargo', limitTag: '72 h', rotTag: 'Rotation', talkTag: 'Interview', group: '{time} {name} starts', groupTag: 'training', talk: 'Interview {time}: {name}', talkMe: 'you are the interviewer', remote: 'remote', count: ['{n} task', '{n} tasks'], free: 'No tasks', left: ['{n} task left', '{n} tasks left'], done: 'All tasks done',
      soon: 'Coming days', soonNone: 'No deadlines in the coming days.', undated: 'No deadline', undatedN: ['{n} mission task has no deadline', '{n} mission tasks have no deadline'], late: ['{n} day overdue', '{n} days overdue'], over: ['Expired {n} day ago', 'Expired {n} days ago'], me: 'Your task',
      goPeople: 'Departure {time}', goCargo: 'Cargo departure {time}', from: 'Rotation {no} starts', to: 'Rotation {no} ends', limit: 'The 72-hour deadline ends ({time})',
      docs: ['{n} member document expires', '{n} member documents expire'], docsLate: ['{n} member document has expired', '{n} member documents have expired'],
      lots: ['{n} batch of items expires', '{n} batches of items expire'], lotsLate: ['{n} batch of items has expired', '{n} batches of items have expired'],
      own: 'Your document expires: {name}', ownLate: 'Your document has expired: {name}', need: 'Provide a document: {name}',
    },
    kom: {
      none: 'No members yet', noneWhy: 'Add team members in the Personnel module.', noComp: 'Composition not set', noCompWhy: 'Specify how many people you need and in which roles.',
      lack: ['{n} person missing', '{n} people missing'], lackWhy: 'Still missing: {list}.', unfit: ['{n} cannot deploy', '{n} cannot deploy'], unfitWhy: 'The documents of some selected people do not allow them to deploy.',
      soon: 'Documents are about to expire', soonWhy: 'There are enough people, but some members’ documents will expire soon.', fine: 'There are enough people', fineWhy: 'Every position is filled and documents are valid.',
      posts: 'positions are already filled', could: 'positions have a member who can deploy', silentN: ['member has not answered yet whether they can deploy', 'members have not answered yet whether they can deploy'],
      unfitN: ['selected person has documents that are not in order', 'selected people have documents that are not in order'], soonN: ['member has documents about to expire', 'members have documents about to expire'], okN: 'members have documents that allow them to deploy now',
    },
    inv: {
      none: 'No boxes yet', noneWhy: 'Add boxes and items in the Inventory module.', check: ['{n} box not checked', '{n} boxes not checked'], checkWhy: 'Boxes checked: {done} of {all}.',
      expired: 'Some items have expired', expiredWhy: 'The boxes have been checked, but some items need to be replaced.', short: 'Items are missing', shortWhy: 'The boxes have been checked, but some contain fewer items than they should.', soon: 'Items are about to expire', soonWhy: 'The boxes have been checked and are full, but some items will expire soon.', fine: 'The boxes are ready', fineWhy: 'All boxes have been checked and are full.',
      checked: 'boxes checked', expiredN: ['batch of items has expired', 'batches of items have expired'], soonN: ['batch expires within {warn} days', 'batches expire within {warn} days'],
      shortN: ['place in a box has fewer items than required', 'places in boxes have fewer items than required'], shipsN: ['shipment being prepared or on the way', 'shipments being prepared or on the way'], hidden: 'Controlled items are not counted here because you cannot see them.',
    },
    mis: {
      none: 'No missions', noneWhy: 'When there is a mission or exercise, you will see its progress here.', left: ['{n} task left', '{n} tasks left'], why: '{kind} “{name}”, stage “{stage}”.', late: 'Departure is late', going: 'Tasks done', noTasks: 'No task list yet',
      days: ['day until departure', 'days until departure'], todayGo: 'Today', todayGoN: 'planned departure', lateN: ['day since the planned departure', 'days since the planned departure'], noDate: 'departure time not set yet', tasks: 'travel and arrival tasks done', stage: 'mission stage', activeN: ['unfinished mission or exercise in total', 'unfinished missions and exercises in total'],
    },
    atr: {
      none: 'No candidates', noneWhy: 'Nobody is in selection right now.', wait: ['{n} document waiting', '{n} documents waiting'], waitWhy: 'Documents sent by candidates need to be reviewed.', fine: 'Nothing is waiting', fineWhy: 'All documents sent have been reviewed.',
      sentN: ['document waiting for review', 'documents waiting for review'], peopleN: ['candidate waiting for your answer', 'candidates waiting for your answer'], activeN: ['candidate in selection', 'candidates in selection'],
    },
    proj: {
      none: 'No plan yet', noneWhy: 'Enter the budget plan in the Projects module.', over: 'The amount is exceeded', overWhy: 'More has been planned or itemised for {year} than allocated.', fine: '{p}% purchased', fineWhy: 'Plan for {year}: {plan}.',
      bought: 'of the {year} plan amount already purchased', askN: ['item with quotes being collected', 'items with quotes being collected'], buyN: ['purchase started', 'purchases started'], doneN: ['item purchased', 'items purchased'],
    },
    man: {
      cannot: 'You cannot deploy', cannotWhy: 'Not suitable for deployment: {list}. New documents are entered by the people who manage the Personnel module.', renew: 'Renew your documents', renewWhy: 'To be renewed: {list}. New documents are entered by the people who manage the Personnel module.', poll: 'Your answer is needed', pollWhy: 'The team is asking whether you can deploy.', soon: 'Documents are about to expire', fine: 'Everything is in order', fineWhy: 'Your documents are valid.',
      badN: ['document needs attention now', 'documents need attention now'], soonN: ['document is about to expire', 'documents are about to expire'], pollN: ['poll waiting for your answer', 'polls waiting for your answer'], okN: 'documents are valid',
      kinds: { pasas: 'passport', skiepai: 'vaccinations', licencija: 'medical licence', sveikata: 'health certificate', vaikai: 'permit to work with children', vairuotojo: 'driving licence', kontaktai: 'contacts', cv: 'CV' },
    },
  },
});
