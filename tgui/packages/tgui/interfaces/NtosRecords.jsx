import { useState } from 'react';
import { Box, Icon, Input, Section } from 'tgui-core/components';
import { createSearch } from 'tgui-core/string';

import { useBackend } from '../backend';
import { NtosWindow } from '../layouts';

export const NtosRecords = (props) => {
  const { act, data } = useBackend();
  const [searchTerm, setSearchTerm] = useState('');
  const { mode, records } = data;

  const isMatchingSearchTerms = createSearch(searchTerm);

  return (
    <NtosWindow width={600} height={800}>
      <NtosWindow.Content scrollable>
        <Section textAlign="center">
          NANOTRASEN PERSONNEL RECORDS (CLASSIFIED)
        </Section>
        <Section>
          <Input
            placeholder="Filter results..."
            value={searchTerm}
            fluid
            textAlign="center"
            onChange={setSearchTerm}
            expensive
          />
        </Section>
        {mode === 'security' &&
          records.map((record) => (
            <Section
              key={record.id}
              hidden={
                !(
                  searchTerm === '' ||
                  isMatchingSearchTerms(
                    record.name +
                      ' ' +
                      record.rank +
                      ' ' +
                      record.species +
                      ' ' +
                      record.gender +
                      ' ' +
                      record.age +
                      ' ' +
                      /* SKYRAT EDIT ADDITION BEGIN - Chronological age */
                      record.chrono_age +
                      ' ' +
                      /* SKYRAT EDIT ADDITION END */
                      record.fingerprint,
                  )
                )
              }
            >
              <Box bold mb={1}>
                <Icon name="user" mr={1} />
                <span>{record.name}</span>
              </Box>
              <Box>
                Rank: <span>{record.rank}</span>
              </Box>
              <Box>
                Species: <span>{record.species}</span>
              </Box>
              <Box>
                Gender: <span>{record.gender}</span>
              </Box>
              {/* SKYRAT EDIT CHANGE - Chronological age, ORIGINAL: Age: {record.age} */}
              <Box>
                Physical Age: <span>{record.age}</span>
              </Box>
              {/* SKYRAT EDIT CHANGE END */}
              {/* SKYRAT EDIT ADDITION BEGIN - Chronological age */}
              <Box>
                Chronological Age: <span>{record.chrono_age}</span>
              </Box>
              {/* SKYRAT EDIT ADDITION END */}
              <Box mb={1}>
                Fingerprint Hash: <span>{record.fingerprint}</span>
              </Box>
              <Box>
                Criminal Status: <span>{record.wanted || 'DELETED'}</span>
              </Box>
            </Section>
          ))}
        {mode === 'medical' &&
          records.map((record) => (
            <Section
              key={record.id}
              hidden={
                !(
                  searchTerm === '' ||
                  isMatchingSearchTerms(
                    record.name +
                      ' ' +
                      record.bloodtype +
                      ' ' +
                      record.mental_status +
                      ' ' +
                      record.physical_status,
                  )
                )
              }
            >
              <Box bold mb={1}>
                <Icon name="user" mr={1} />
                <span>{record.name}</span>
              </Box>
              {/* SKYRAT EDIT ADDITION BEGIN - Chronological age */}
              <Box>
                Physical Age: <span>{record.age}</span>
              </Box>
              <Box>
                Chronological Age: <span>{record.chrono_age}</span>
              </Box>
              {/* SKYRAT EDIT ADDITION END */}
              <Box>
                Bloodtype: <span>{record.bloodtype}</span>
              </Box>
              <Box>Minor Disabilities:</Box>
              {record.mi_dis?.split('<br>').map((entry, index) => (
                <Box key={index}>
                  &#8226; <span>{entry}</span>
                </Box>
              ))}
              <Box>Major Disabilities:</Box>
              {record.ma_dis?.split('<br>').map((entry, index) => (
                <Box key={index}>
                  &#8226; <span>{entry}</span>
                </Box>
              ))}
              <Box mt={1}>
                Notes: <span>{record.notes}</span>
              </Box>
            </Section>
          ))}
      </NtosWindow.Content>
    </NtosWindow>
  );
};
