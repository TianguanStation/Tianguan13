import { useLayoutEffect, useRef, useState } from 'react';
import transparency_checkerboard from 'tgui/assets/transparency_checkerboard.svg';
import {
  type BooleanStyleMap,
  computeBoxProps,
  type StringStyleMap,
} from 'tgui-core/ui';
import { colorToCssString } from '../colorSpaces';
import { useClickAndDragEventHandler, useDimensions } from '../helpers';
import type {
  BorderStyleProps,
  EditorColor,
  IncludeOrOmitEntireType,
  InlineStyle,
  Layer,
  StringLayer,
} from '../Types/types';

type AdvancedCanvasMouseEventHandler = (
  event: MouseEvent,
  ref: React.RefObject<HTMLCanvasElement | null>,
) => void;

type AdvancedCanvasClickHandler = {
  onClick: AdvancedCanvasMouseEventHandler;
};
type AdvancedCanvasClickAndDragHandlers = Partial<{
  onMouseDown: AdvancedCanvasMouseEventHandler;
  onMouseMove: AdvancedCanvasMouseEventHandler;
  onMouseUp: AdvancedCanvasMouseEventHandler;
}>;

type AdvancedCanvasEventHandlers =
  | AdvancedCanvasClickHandler
  | AdvancedCanvasClickAndDragHandlers;

export type AdvancedCanvasPropsBase = {
  data: Layer | StringLayer;
  showGrid?: boolean;
  border?: BorderStyleProps;
  background?: string | string[];
  backdropColor?: string;
  /** View-only rotation in degrees (multiples of 90); never mutates pixel data. */
  rotation?: number;
} & Partial<BooleanStyleMap & StringStyleMap & InlineStyle>;

type AdvancedCanvasProps = IncludeOrOmitEntireType<
  AdvancedCanvasEventHandlers,
  AdvancedCanvasPropsBase
>;

const propsHaveClickHandler = (
  props: AdvancedCanvasProps,
): props is AdvancedCanvasPropsBase & AdvancedCanvasClickHandler =>
  Object.keys(props).includes('onClick');
const propsHaveClickAndDragHandlers = (
  props: AdvancedCanvasProps,
): props is AdvancedCanvasPropsBase & AdvancedCanvasClickAndDragHandlers => {
  const keys = Object.keys(props);
  return keys.includes('onMouseMove') || keys.includes('onMouseUp');
};

const extractBaseProps = (props: AdvancedCanvasProps) => {
  switch (true) {
    case propsHaveClickHandler(props): {
      const { onClick, ...rest } = props;
      return { ...rest };
    }
    case propsHaveClickAndDragHandlers(props): {
      const { onMouseDown, onMouseMove, onMouseUp, ...rest } = props;
      return { ...rest };
    }
    default:
      return props;
  }
};

export const AdvancedCanvas = (props: AdvancedCanvasProps) => {
  const {
    data,
    showGrid,
    border: borderProps,
    background,
    backdropColor,
    rotation = 0,
    ...rest
  } = extractBaseProps(props);
  const { onClick } = propsHaveClickHandler(props) ? props : {};
  const imageHeight = data.length;
  const imageWidth = data.at(0)?.length ?? 0;
  const quarterTurns = ((Math.round(rotation / 90) % 4) + 4) % 4;
  const swapped = quarterTurns % 2 === 1;
  const displayWidth = swapped ? imageHeight : imageWidth;
  const displayHeight = swapped ? imageWidth : imageHeight;
  const parentRef = useRef<HTMLDivElement>(null);
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const [parentWidth, parentHeight] = useDimensions(parentRef);
  const [[canvasWidth, canvasHeight], setCanvasDimensions] = useState<
    [number, number]
  >([0, 0]);
  const mouseDownHandler = propsHaveClickAndDragHandlers(props)
    ? useClickAndDragEventHandler(
        canvasRef,
        props.onMouseDown,
        props.onMouseMove,
        props.onMouseUp,
      )
    : undefined;
  useLayoutEffect(() => {
    const parent = parentRef.current;
    if (!parent) return;
    const { width: parentWidth, height: parentHeight } =
      parent.getBoundingClientRect();
    const scalingFactor = Math.floor(
      Math.min(parentWidth / displayWidth, parentHeight / displayHeight),
    );
    setCanvasDimensions([
      displayWidth * scalingFactor,
      displayHeight * scalingFactor,
    ]);
  }, [displayWidth, displayHeight, parentWidth, parentHeight, parentRef]);
  useLayoutEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) {
      return;
    }
    const scalingFactor = canvasWidth / displayWidth;
    const context = canvas.getContext('2d')!;
    context.clearRect(0, 0, canvasWidth, canvasHeight);
    if (backdropColor) {
      context.fillStyle = backdropColor;
      context.fillRect(0, 0, canvasWidth, canvasHeight);
    }
    data.forEach((row: string[] | EditorColor[], y) => {
      row.forEach((pixel: string | EditorColor, x) => {
        context.fillStyle =
          typeof pixel === 'string' ? pixel : colorToCssString(pixel);
        let destX: number;
        let destY: number;
        switch (quarterTurns) {
          case 1:
            destX = imageHeight - 1 - y;
            destY = x;
            break;
          case 2:
            destX = imageWidth - 1 - x;
            destY = imageHeight - 1 - y;
            break;
          case 3:
            destX = y;
            destY = imageWidth - 1 - x;
            break;
          default:
            destX = x;
            destY = y;
        }
        context.fillRect(
          destX * scalingFactor,
          destY * scalingFactor,
          scalingFactor,
          scalingFactor,
        );
      });
    });
    if (showGrid && scalingFactor >= 5) {
      context.beginPath();
      context.strokeStyle = 'black';
      context.lineWidth = 2;
      for (let y = 0; y <= canvasHeight; y += scalingFactor) {
        context.moveTo(0, y);
        context.lineTo(canvasWidth, y);
      }
      for (let x = 0; x <= canvasWidth; x += scalingFactor) {
        context.moveTo(x, 0);
        context.lineTo(x, canvasHeight);
      }
      context.stroke();
    }
    // 视图旋转后，在原图底边所在的一侧画一条标记带，避免分不清方向。
    if (quarterTurns !== 0 && canvasWidth > 0 && canvasHeight > 0) {
      const marker = Math.max(3, Math.min(8, scalingFactor));
      context.fillStyle = 'rgba(255, 196, 0, 0.75)';
      switch (quarterTurns) {
        case 1: // 顺时针 90°：原底边在左
          context.fillRect(0, 0, marker, canvasHeight);
          break;
        case 2: // 180°：原底边在上
          context.fillRect(0, 0, canvasWidth, marker);
          break;
        case 3: // 顺时针 270°：原底边在右
          context.fillRect(canvasWidth - marker, 0, marker, canvasHeight);
          break;
      }
    }
  }, [
    JSON.stringify(data),
    canvasWidth,
    canvasHeight,
    canvasRef,
    showGrid,
    backdropColor,
    displayWidth,
    quarterTurns,
  ]);
  return (
    <div
      ref={parentRef}
      {...computeBoxProps({
        ...rest,
        inline: true,
        align: 'center',
        verticalAlign: 'middle',
      })}
    >
      <canvas
        width={canvasWidth}
        height={canvasHeight}
        ref={canvasRef}
        onClick={onClick && ((ev) => onClick(ev.nativeEvent, canvasRef))}
        onMouseDown={mouseDownHandler}
        style={{
          backgroundImage: [
            ...(Array.isArray(background)
              ? background
              : background
                ? [background]
                : []),
            `url(${transparency_checkerboard})`,
          ].join(','),
          outline: '2px solid black',
          ...borderProps,
        }}
      />
    </div>
  );
};
