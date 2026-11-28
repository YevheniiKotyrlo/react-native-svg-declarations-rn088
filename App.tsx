import Svg, { Circle } from 'react-native-svg';

export function App() {
  return (
    <Svg width={24} height={24}>
      <Circle cx={12} cy={12} r={10} fill="tomato" />
    </Svg>
  );
}
