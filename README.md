# react-native-svg declarations against React Native 0.88 types

An app whose only import is `react-native-svg` (`App.tsx`), type-checked with `strict`,
`exactOptionalPropertyTypes` and `skipLibCheck: false` (`tsconfig.json`) against `react-native@0.88.1`
and `typescript@7.0.2`. The control, `Control.tsx` (`tsconfig.control.json`), imports only
`react-native` under the same options: the errors it reports are `react-native`'s own
(https://github.com/react/react-native/issues/59647), and what `App.tsx` reports beyond them is
what the `react-native-svg` import adds.

`repro.sh` builds react-native-svg from a branch the way it is published (`yarn bob`, `npm pack`),
installs the tarball here and runs `tsc` on both:

```sh
./repro.sh                      # software-mansion/react-native-svg, main
./repro.sh <repository URL> <branch>
```

It exits 1 while the `react-native-svg` import adds errors, all of them in
`node_modules/react-native-svg`; 0 once it adds none; and 2 when a step fails or an error shows
anywhere else. Needs git, Node.js 22.13 or later and npm; yarn 1.22.22 is run through `npx`.
