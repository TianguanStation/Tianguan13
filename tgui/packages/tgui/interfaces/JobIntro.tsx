// THIS IS A TIANGUAN UI FILE
import { useEffect, useState } from 'react';
import { Box, Button, Section, Stack } from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type JobIntroData = {
  job_name: string;
  hud_icon: string | null;
  close_delay_seconds: number;
  intro: string;
  should: string;
  should_not: string;
  guide: string;
};

/** 岗位介绍：沿用反派情报页的分区式布局；未配置内容的岗位显示占位文本。 */
export const JobIntro = () => {
  const { act, data } = useBackend<JobIntroData>();
  const {
    job_name,
    hud_icon,
    close_delay_seconds,
    intro,
    should,
    should_not,
    guide,
  } = data;
  const [close_seconds_left, setCloseSecondsLeft] =
    useState(close_delay_seconds);

  useEffect(() => {
    if (close_seconds_left <= 0) {
      return;
    }
    const timer = setTimeout(() => {
      setCloseSecondsLeft((seconds) => Math.max(0, seconds - 1));
    }, 1000);
    return () => clearTimeout(timer);
  }, [close_seconds_left]);

  return (
    <Window width={620} height={580} title="岗位介绍" canClose={false}>
      <Window.Content scrollable>
        <Stack vertical>
          <Stack.Item mb={1}>
            <Stack align="center">
              <Stack.Item>
                {!!hud_icon && (
                  <img
                    className="JobIntro__hud"
                    width="128"
                    height="128"
                    alt=""
                    src={`data:image/png;base64,${hud_icon}`}
                    style={{ display: 'block', imageRendering: 'pixelated' }}
                  />
                )}
              </Stack.Item>
              <Stack.Item ml={1}>
                <Box className="JobIntro__job-name" fontSize="28px" bold>
                  {job_name}
                </Box>
              </Stack.Item>
            </Stack>
          </Stack.Item>

          <Stack.Item>
            <Section title="职业介绍" minHeight="220px" mb={0}>
              <Box style={{ whiteSpace: 'pre-wrap', lineHeight: 1.5 }}>
                {intro}
              </Box>
            </Section>
          </Stack.Item>

          <Stack.Item mt={1}>
            <Stack>
              <Stack.Item width="50%" pr={0.5}>
                <Section
                  mb={0}
                  title={
                    <Box as="span" color="blue">
                      你该做什么
                    </Box>
                  }
                  style={{ border: '1px solid var(--color-blue)' }}
                >
                  <Box style={{ whiteSpace: 'pre-wrap', lineHeight: 1.5 }}>
                    {should}
                  </Box>
                </Section>
              </Stack.Item>
              <Stack.Item width="50%" pl={0.5}>
                <Section
                  mb={0}
                  title={
                    <Box as="span" color="red">
                      你不该做什么
                    </Box>
                  }
                  style={{ border: '1px solid var(--color-red)' }}
                >
                  <Box style={{ whiteSpace: 'pre-wrap', lineHeight: 1.5 }}>
                    {should_not}
                  </Box>
                </Section>
              </Stack.Item>
            </Stack>
          </Stack.Item>

          <Stack.Item mt={1}>
            <Section
              mb={0}
              title={
                <Box as="span" color="yellow">
                  基础操作指南
                </Box>
              }
              style={{ border: '1px solid var(--color-yellow)' }}
            >
              <Box style={{ whiteSpace: 'pre-wrap', lineHeight: 1.5 }}>
                {guide}
              </Box>
            </Section>
          </Stack.Item>

          <Stack.Item mt={1}>
            <Box textAlign="right">
              <Button
                disabled={close_seconds_left > 0}
                onClick={() => act('close')}
              >
                {close_seconds_left > 0
                  ? `我知道了（${close_seconds_left} 秒）`
                  : '我知道了'}
              </Button>
            </Box>
          </Stack.Item>
        </Stack>
      </Window.Content>
    </Window>
  );
};
