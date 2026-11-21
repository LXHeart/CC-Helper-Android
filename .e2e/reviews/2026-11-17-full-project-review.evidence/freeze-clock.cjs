'use strict';
// All data and IO in these probes are synthetic. Freeze only the child process clock.
const RealDate = Date;
const fixed = RealDate.parse('2026-11-17T12:00:00+08:00');
global.Date = class extends RealDate {
  constructor(...args) { super(...(args.length ? args : [fixed])); }
  static now() { return fixed; }
};
